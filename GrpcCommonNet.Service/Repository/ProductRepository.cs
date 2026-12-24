using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.Product;
using GrpcCommonNet.Proto.Utils;
using GrpcCommonNet.Service.Models;
using Microsoft.AspNetCore.Identity;
using MySql.Data.MySqlClient;
using Org.BouncyCastle.Asn1.Ocsp;
using System.Data;
using System.Data.Common;
using System.Reflection.PortableExecutable;

namespace GrpcCommonNet.Service.Repository
{
    public class ProductRepository
    {
        private readonly string _connectionString = "";
        private readonly ILogger<ContragentRepository> _logger;
        private readonly string sqlTree =
            $@"
CREATE TEMPORARY TABLE IF NOT EXISTS Tmp (
	id int PRIMARY KEY
);

TRUNCATE TABLE Tmp;

-- Вставка уникальных значений из поля ids таблицы Products в таблицу Tmp
INSERT IGNORE INTO Tmp (id)
WITH RECURSIVE CteRecursiveIds (product_id, id_str, remainder) AS ( 
-- Базовый член: инициализация для каждой строки в Products
    SELECT
        P.MGoodGroupId product_id,
        SUBSTRING_INDEX(P.ParentIds, ',', 1) AS id_str,
        -- Остаток строки после первого числа
        SUBSTRING(P.ParentIds, LENGTH(SUBSTRING_INDEX(P.ParentIds, ',', 1)) + 2) AS remainder
    FROM global_db.rfr_goods_tree P
		LEFT JOIN global_db.good_trademarks TM ON TM.Id = P.GoodTrademarkId
 
    WHERE 1 = 1
		AND (REPLACE(TRIM(IFNULL(@_MCode, '')), '%', '') = ''
			OR P.MCode LIKE CONCAT('%',@_MCode,'%')
			OR P.Name LIKE CONCAT('%',@_MCode,'%'))
		AND (IFNULL(@_ProducerId, 0) = 0 OR P.ProducerId = @_ProducerId)
		AND (REPLACE(TRIM(IFNULL(@_ProducerGoodCode, '')), '%', '') = '' OR P.ProducerGoodCode LIKE CONCAT('%',@_ProducerGoodCode,'%'))
		AND (REPLACE(TRIM(IFNULL(@_OurGoodCode, '')), '%', '') = '' OR P.OurGoodCode LIKE CONCAT('%',@_OurGoodCode,'%'))
		AND (REPLACE(TRIM(IFNULL(@_GoodTradeMarkName, '')), '%', '') = '' OR TM.Name LIKE CONCAT('%',@_GoodTradeMarkName,'%'))
		AND (@_Act = 0
				OR (@_Act = 1  AND P.Card_Show_Flag = 0 )
				OR (@_Act = 2  AND P.Card_Show_Flag = 1 )
				OR (@_Act = 3  AND P.Card_Show_Flag = 2 )
         )
		and P.IsGoodKind = 1
    	and LENGTH(P.ParentIds) > 0
    UNION ALL
    -- Рекурсивный член: извлечение следующего числа
    SELECT
        C.product_id,
        SUBSTRING_INDEX(C.remainder, ',', 1) AS id_str,
        -- Новый остаток строки
        SUBSTRING(C.remainder, LENGTH(SUBSTRING_INDEX(C.remainder, ',', 1)) + 2) AS remainder
    FROM CteRecursiveIds C
    -- Условие продолжения рекурсии
    WHERE C.remainder != ''
)
-- Окончательный выбор уникальных значений для вставки
SELECT DISTINCT CAST(id_str AS UNSIGNED) AS id
FROM CteRecursiveIds
-- Если строка начинается с запятой или пуста после обработки (хотя WHERE P.ids > 0 уже помогает)
WHERE id_str REGEXP '^[0-9]+$'
ON DUPLICATE KEY UPDATE id = id; -- Используется IGNORE или ON DUPLICATE для обработки уникальности
";

        public ProductRepository(ILogger<ContragentRepository> logger, IConfiguration configuration)
        {
            _logger = logger;
            _connectionString = configuration.GetConnectionString("MySql");
        }

        #region  Методы получения дынных для дерева
        public async Task<List<CatalogLine>> TreeAsync(CatalogFilterRequest request, UserData userData)
        {
            List<CatalogLine> catalogLines = new List<CatalogLine>();
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                using var cmd = conn.CreateCommand();
                cmd.CommandText = sqlTree;  // Получение временной таблицы Tmp с нужными id
                cmd.CommandText += $@"
                    select T.*, P.*
	                from global_db.rfr_goods_tree P
	                    left join Tmp T on T.id = P.MGoodGroupId
                    where 1 = 1
	                    and P.IsGood = 0 and P.IsWork = 0 and P.IsService = 0
	                    and id is not null
                    order by P.ParentMCodes ;
                ";

                cmd.Parameters.AddWithValue("@_MCode", request.Name);
                cmd.Parameters.AddWithValue("@_ID", request.Id);
                cmd.Parameters.AddWithValue("@_IsWork", (int)request.Type);
                cmd.Parameters.AddWithValue("@_TotalNotNull", null);
                cmd.Parameters.AddWithValue("@_ProducerGoodCode", request.ProducerCode);
                cmd.Parameters.AddWithValue("@_OurGoodCode", request.OurCode);
                cmd.Parameters.AddWithValue("@_GoodTradeMarkName", request.TrademarkName);
                cmd.Parameters.AddWithValue("@_Act", request.Actived);
                cmd.Parameters.AddWithValue("@_ShowAllTree", null);
                cmd.Parameters.AddWithValue("_ProducerId", null);

                using var rdr = await cmd.ExecuteReaderAsync();
                while (rdr.Read())
                {
                    CatalogLine catalogLine = new CatalogLine();
                    catalogLine = CatalogLineFill(rdr);
                    catalogLines.Add(catalogLine);
                }
                return catalogLines;
            }
            catch (Exception ex)
            {
                throw new Exception("Ошибка в TreeAsync:", ex);
            }
        }
        #endregion

        #region Методы получение данных "товаров"
        /// <summary>
        /// Товары (работы, услуги) по фильтру. catalog_id — только товары этой ветки каталога
        /// (ParentIds товара содержит узел); 0 — без отбора по каталогу.
        /// </summary>
        public async Task<List<Product>> ListAsync(ProductFilterRequest request, UserData userData)
        {
            List<Product> products = new List<Product>();
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                using var cmd = conn.CreateCommand();
                // Только столбцы, которые читает ProductFill. Не P.* и не TM.*: good_trademarks.Logo (longblob)
                // уходил с каждым товаром марки — на весь каталог это ~20 МБ картинок за запрос.
                cmd.CommandText = @"
                    select P.MGoodGroupId, P.MCode, P.Name, P.ParentId, P.ParentIds, P.ParentMCodes,
                           P.IsService, P.IsWork, P.UnitId, P.ProducerGoodCode, P.OurGoodCode, P.PLName,
                           P.QtyForPrice_Purchase_Global, u.Rem AS Rem
                    from global_db.rfr_goods_tree P
                        left join global_db.rfr_units u on u.UnitId = P.UnitId
                    where 1 = 1
	                    and (P.IsGood = 1 or P.IsWork = 1 or P.IsService = 1)
	                    AND (@_CatalogId = 0 OR FIND_IN_SET(@_CatalogId, P.ParentIds) > 0)
	                    AND (REPLACE(TRIM(IFNULL(@_MCode, '')), '%', '') = ''
		                    OR P.MCode LIKE CONCAT('%',@_MCode,'%')
		                    OR P.Name LIKE CONCAT('%',@_MCode,'%'))
	                    AND (IFNULL(@_ProducerId, 0) = 0 OR P.ProducerId = @_ProducerId)
	                    AND (IFNULL(@_TrademarkId, 0) = 0 OR P.GoodTrademarkId = @_TrademarkId)
                    order by P.ParentMCodes, P.Name;";
                cmd.Parameters.AddWithValue("@_MCode", request.NameCode ?? string.Empty);
                cmd.Parameters.AddWithValue("@_CatalogId", request.CatalogId);
                cmd.Parameters.AddWithValue("@_ProducerId", request.ProducerId);
                cmd.Parameters.AddWithValue("@_TrademarkId", request.TrademarkId);

                using var rdr = await cmd.ExecuteReaderAsync();
                DataTable? schemaTable = rdr.GetSchemaTable();

                while (await rdr.ReadAsync())
                    products.Add(ProductFill(rdr, schemaTable));
                return products;
            }
            catch (Exception ex)
            {
                throw new Exception("Ошибка в ListAsync: " + ex.Message, ex);
            }
        }


        /// <summary>
        /// Товар по Id для формы товара: поля списка, производитель (наименование и префикс)
        /// и торговая марка. null — нет такого товара.
        /// </summary>
        public async Task<Product?> GetAsync(int id)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                using var cmd = conn.CreateCommand();
                cmd.CommandText = @"
                    select P.MGoodGroupId, P.MCode, P.Name, P.ParentId, P.ParentIds, P.ParentMCodes,
                           P.IsService, P.IsWork, P.UnitId, P.ProducerGoodCode, P.OurGoodCode, P.PLName,
                           P.QtyForPrice_Purchase_Global, u.Rem AS Rem,
                           P.ProducerId, s.MCODE_SUBJ AS Producer_Name, s.Prefix AS Producer_Prefix,
                           P.GoodTrademarkId
                    from global_db.rfr_goods_tree P
                        left join global_db.rfr_units u on u.UnitId = P.UnitId
                        left join global_db.m_subject s on s.ID_M_SUBJ = P.ProducerId
                    where P.MGoodGroupId = @Id;";
                cmd.Parameters.AddWithValue("@Id", id);

                using var rdr = await cmd.ExecuteReaderAsync();
                DataTable? schemaTable = rdr.GetSchemaTable();
                if (!await rdr.ReadAsync()) return null;

                Product product = ProductFill(rdr, schemaTable);
                product.TrademarkId = Int(rdr, "GoodTrademarkId");
                if (Int(rdr, "ProducerId") > 0)
                    product.Vendor = new Contragent
                    {
                        Id = Int(rdr, "ProducerId"),
                        Name = Str(rdr, "Producer_Name"),
                        Prefix = Str(rdr, "Producer_Prefix")
                    };
                return product;
            }
            catch (Exception ex)
            {
                throw new Exception("Ошибка в GetAsync: " + ex.Message, ex);
            }
        }

        /// <summary>Создание товара в виде каталога (global_db.Product_Create). Возвращает Id.</summary>
        public async Task<int> CreateAsync(Product product)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                using var cmd = new MySqlCommand("global_db.Product_Create", conn) { CommandType = CommandType.StoredProcedure };
                cmd.Parameters.AddWithValue("p_parent_id", product.ParentId);
                AddFields(cmd, product);
                cmd.Parameters.Add(new MySqlParameter("p_id", MySqlDbType.Int32) { Direction = ParameterDirection.Output });
                await cmd.ExecuteNonQueryAsync();
                return Convert.ToInt32(cmd.Parameters["p_id"].Value);
            }
            catch (Exception ex)
            {
                throw new Exception("Ошибка в CreateAsync: " + ex.Message, ex);
            }
        }

        /// <summary>
        /// Изменение товара по маске (global_db.Product_Update). Пустая маска — все поля формы.
        /// </summary>
        public async Task UpdateAsync(Product product, IEnumerable<string>? mask)
        {
            string[] all = { "name", "name_our", "type", "unit_id", "vendor", "trademark_id", "producer_code", "our_code" };
            List<string> fields = mask?.Where(f => all.Contains(f)).ToList() ?? new List<string>();
            if (fields.Count == 0) fields = all.ToList();
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                using var cmd = new MySqlCommand("global_db.Product_Update", conn) { CommandType = CommandType.StoredProcedure };
                cmd.Parameters.AddWithValue("p_id", product.Id);
                cmd.Parameters.AddWithValue("p_mask", string.Join(",", fields));
                AddFields(cmd, product);
                await cmd.ExecuteNonQueryAsync();
            }
            catch (Exception ex)
            {
                throw new Exception("Ошибка в UpdateAsync: " + ex.Message, ex);
            }
        }

        /// <summary>Параметры полей формы товара для Product_Create / Product_Update.</summary>
        private static void AddFields(MySqlCommand cmd, Product product)
        {
            MySqlParameterCollection p = cmd.Parameters;
            p.AddWithValue("p_mcode", product.Name ?? string.Empty);
            p.AddWithValue("p_name", product.NameOur ?? string.Empty);
            p.AddWithValue("p_type", (int)product.Type);
            p.AddWithValue("p_unit_id", DbNullIfZero((int)(product.UnitId != 0 ? product.UnitId : product.Unit?.Id ?? 0)));
            p.AddWithValue("p_producer_id", DbNullIfZero(product.Vendor?.Id ?? 0));
            p.AddWithValue("p_trademark_id", DbNullIfZero(product.TrademarkId));
            p.AddWithValue("p_producer_code", product.ProducerCode ?? string.Empty);
            p.AddWithValue("p_our_code", product.OurCode ?? string.Empty);
        }

        /// <summary>Торговые марки; producerId > 0 — только марки этого производителя.</summary>
        public async Task<List<Trademark>> ListTrademarksAsync(int producerId)
        {
            var list = new List<Trademark>();
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                using var cmd = conn.CreateCommand();
                // Без Logo (longblob)
                cmd.CommandText = @"
                    select t.Id, t.Name, t.ProducerId
                      from global_db.good_trademarks t
                     where @ProducerId = 0 or t.ProducerId = @ProducerId
                     order by t.Name;";
                cmd.Parameters.AddWithValue("@ProducerId", producerId);
                using var rdr = await cmd.ExecuteReaderAsync();
                while (await rdr.ReadAsync())
                    list.Add(new Trademark
                    {
                        Id = Int(rdr, "Id"),
                        Name = Str(rdr, "Name").Trim(),
                        ProducerId = Int(rdr, "ProducerId")
                    });
                return list;
            }
            catch (Exception ex)
            {
                throw new Exception("Ошибка в ListTrademarksAsync: " + ex.Message, ex);
            }
        }

        /// <summary>
        /// Производители: контрагенты, уже указанные производителем у товаров каталога, и владельцы торговых марок.
        /// </summary>
        public async Task<List<Contragent>> ListProducersAsync()
        {
            var list = new List<Contragent>();
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                using var cmd = conn.CreateCommand();
                cmd.CommandText = @"
                    select s.ID_M_SUBJ, s.MCODE_SUBJ, s.Prefix
                      from global_db.m_subject s
                     where s.ID_M_SUBJ in (select g.ProducerId from global_db.rfr_goods_tree g where g.ProducerId is not null)
                        or s.ID_M_SUBJ in (select t.ProducerId from global_db.good_trademarks t where t.ProducerId is not null)
                     order by s.MCODE_SUBJ;";
                using var rdr = await cmd.ExecuteReaderAsync();
                while (await rdr.ReadAsync())
                    list.Add(new Contragent
                    {
                        Id = Int(rdr, "ID_M_SUBJ"),
                        Name = Str(rdr, "MCODE_SUBJ").Trim(),
                        Prefix = Str(rdr, "Prefix").Trim()
                    });
                return list;
            }
            catch (Exception ex)
            {
                throw new Exception("Ошибка в ListProducersAsync: " + ex.Message, ex);
            }
        }

        #endregion

        #region  Внутренние методы

        private CatalogLine CatalogLineFill(DbDataReader rdr)
        {
            CatalogLine catalogLine = new CatalogLine();
            catalogLine.Id = rdr["MGoodGroupId"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["MGoodGroupId"]);
            catalogLine.ParentId = rdr["ParentId"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["ParentId"]);
            catalogLine.ParentIds = rdr["ParentIds"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["ParentIds"]);
            catalogLine.Name = rdr["MCode"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["MCode"]);
            catalogLine.ParentNames = rdr["ParentMCodes"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["ParentMCodes"]);
            // Тип строки каталога: 0 — группа, 1 — вид товара (в вид добавляются товары)
            catalogLine.TypeLine = rdr["IsGoodKind"] == DBNull.Value ? 0 : (Convert.ToInt32(rdr["IsGoodKind"]) != 0 ? 1 : 0);

            return catalogLine;
        }

        private Product ProductFill(DbDataReader rdr, DataTable? schema)
        {
            Product product = new Product
            {
                Id = Int(rdr, "MGoodGroupId"),
                Name = Str(rdr, "MCode"),
                ParentId = Int(rdr, "ParentId"),
                ParentIds = Str(rdr, "ParentIds"),
                ParentNames = Str(rdr, "ParentMCodes"),
                Type = TypeOf(Int(rdr, "IsService"), Int(rdr, "IsWork")),
                UnitId = Int(rdr, "UnitId"),
                ProducerCode = Str(rdr, "ProducerGoodCode"),
                OurCode = Str(rdr, "OurGoodCode"),
                // Полное наименование; пустое заменяется кратким (MCode) — по нему сортируется список товаров
                NameOur = string.IsNullOrWhiteSpace(Str(rdr, "Name")) ? Str(rdr, "MCode") : Str(rdr, "Name"),
                NamePricelist = Str(rdr, "PLName"),
                PurchaseQty = MyConvert.ToDecimalValueField(rdr, "QtyForPrice_Purchase_Global", schema),
                Unit = new Unit
                {
                    Id = Int(rdr, "UnitId"),
                    Rem = Str(rdr, "Rem")
                }
            };
            return product;
        }

        /// <summary>Тип товара: услуга — IsService = 1, наша продукция — IsWork = 2, иначе товар.</summary>
        private static TypeProduct TypeOf(int isService, int isWork) =>
            isService != 0 ? TypeProduct.Service : isWork == 2 ? TypeProduct.OurProduct : TypeProduct.Goods;

        private static object DbNullIfZero(int value) => value == 0 ? DBNull.Value : value;

        private static int Int(DbDataReader rdr, string field)
        {
            object value = rdr[field];
            return value == null || value == DBNull.Value ? 0 : Convert.ToInt32(value);
        }

        private static string Str(DbDataReader rdr, string field)
        {
            object value = rdr[field];
            return value == null || value == DBNull.Value ? string.Empty : Convert.ToString(value) ?? string.Empty;
        }

        #endregion

    }
}
