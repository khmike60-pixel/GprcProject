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
                           P.IsService, P.UnitId, P.ProducerGoodCode, P.OurGoodCode, P.PLName,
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
            //catalogLine.IsProductKind = rdr["IsGoodKind"] == DBNull.Value ? false : Convert.ToBoolean(rdr["IsGoodKind"]);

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
                Type = Int(rdr, "IsService") != 0 ? TypeProduct.Service : TypeProduct.Goods,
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
