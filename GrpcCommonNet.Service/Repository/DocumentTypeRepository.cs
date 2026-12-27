using Google.Protobuf.WellKnownTypes;
using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.DocumentType;
using GrpcCommonNet.Library.Product;
using GrpcCommonNet.Proto.Utils;
using GrpcCommonNet.Service.Models;
using MySql.Data.MySqlClient;
using System.Data.Common;

namespace GrpcCommonNet.Service.Repository
{
    public class DocumentTypeRepository
    {
        private readonly string _connectionString = "";
        private readonly ILogger<DocumentTypeRepository> _logger;

        public DocumentTypeRepository(ILogger<DocumentTypeRepository> logger, IConfiguration configuration)
        {
            _logger = logger;
            _connectionString = configuration.GetConnectionString("MySql");
        }

        #region Методы работы с типами документов
        
        public async Task<DocumentType> GetByIdAsync(int id)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                using var cmd = conn.CreateCommand();
                cmd.CommandText = $@"
                    Select 
                        t.*, p.DocumentType_Name as ParentName
                    FROM hubtrade.documenttypes t
                        left join hubtrade.documenttypes p on p.documenttype_id = t.parentid
                    WHERE t.documenttype_id = @id;
                ";
                cmd.Parameters.AddWithValue("id", id);   
                using var rdr = await cmd.ExecuteReaderAsync();

                // Нет записи — null: сервис отвечает NotFound
                if (await rdr.ReadAsync())
                    return FillDocType(rdr);
                return null;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in GetByIdAsync: " + ex.Message);
                throw;

            }
        }

        public async Task<List<DocumentType>> GetBranchAsync(string head)
        {
            try
            {
                List<DocumentType> docTypes = new List<DocumentType>();
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                using var cmd = new MySqlCommand("hubtrade.DocType_GetBranch",conn);
                cmd.CommandType = System.Data.CommandType.StoredProcedure;
                cmd.Parameters.AddWithValue("Code", head);

                using var rdr = await cmd.ExecuteReaderAsync();

                while (await rdr.ReadAsync())
                    docTypes.Add(FillDocType(rdr));

                return docTypes;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in GetBranchAsync: " + ex.Message);
                throw;
            }

        }

        public async Task<List<DocumentType>> GetChildsAsync(string head)
        {
            try
            {
                List<DocumentType> docTypes = new List<DocumentType>();
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                using var cmd = new MySqlCommand("hubtrade.DocType_GetChilds", conn);
                cmd.CommandType = System.Data.CommandType.StoredProcedure;
                cmd.Parameters.AddWithValue("Code", head);

                using var rdr = await cmd.ExecuteReaderAsync();

                while (await rdr.ReadAsync())
                    docTypes.Add(FillDocType(rdr));

                return docTypes;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in GetChildsAsync: " + ex.Message);
                throw;
            }

        }

        /// <summary>
        /// Создание типа через hubtrade.DocType_Create: одна транзакция, пути ids/Parents заполняет процедура.
        /// Тип создаётся под любым узлом, код — из запроса.
        /// </summary>
        public async Task<DocumentType> CreateDocumentTypeAsync(DocumentType documentType)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                using var cmd = new MySqlCommand("hubtrade.DocType_Create", conn);
                cmd.CommandType = System.Data.CommandType.StoredProcedure;

                cmd.Parameters.AddWithValue("p_parent_id", DbNullIfZero(documentType.Parent?.Id ?? 0));
                cmd.Parameters.AddWithValue("p_name", documentType.Name);
                cmd.Parameters.AddWithValue("p_code", DbNullIfEmpty(documentType.Code));
                cmd.Parameters.AddWithValue("p_form", DbNullIfEmpty(documentType.Form));
                cmd.Parameters.AddWithValue("p_kind_id", DbNullIfZero(documentType.KindId));
                cmd.Parameters.AddWithValue("p_contract_currency_type", DbNullIfZero(documentType.CurrencyType));
                cmd.Parameters.AddWithValue("p_country_currency_id", DbNullIfZero(documentType.CountryCurrencyId));
                cmd.Parameters.AddWithValue("p_data", StructToDb(documentType.Data));
                cmd.Parameters.AddWithValue("p_view_master", DbNullIfEmpty(documentType.ViewMaster));
                cmd.Parameters.AddWithValue("p_view_detail", DbNullIfEmpty(documentType.ViewDetail));
                cmd.Parameters.AddWithValue("p_is_default", documentType.IsDefault);
                cmd.Parameters.AddWithValue("p_is_contract", documentType.IsContract);
                cmd.Parameters.AddWithValue("p_approved_user_id", DbNullIfZero(documentType.Approved?.Id ?? 0));
                cmd.Parameters.AddWithValue("p_approved_by", DbNullIfEmpty(documentType.Approved?.Symbol));
                cmd.Parameters.AddWithValue("p_approved_date", TimestampToDb(documentType.Approved?.Date));
                cmd.Parameters.AddWithValue("p_doc_kind", DbNullIfEmpty(documentType.DocKind));   // учитывается только у типа в корне
                var pId = cmd.Parameters.Add("p_id", MySqlDbType.Int32);
                pId.Direction = System.Data.ParameterDirection.Output;

                // Процедура возвращает созданный тип в том же виде, что GetByIdAsync (t.*, ParentName)
                using var rdr = await cmd.ExecuteReaderAsync();
                if (await rdr.ReadAsync())
                    return FillDocType(rdr);
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in CreateDocumentTypeAsync: " + ex.Message);
                throw;
            }
            return null;
        }

        /// <summary>
        /// Изменение типа через hubtrade.DocType_Update: одна транзакция; при смене названия
        /// процедура пересчитывает Parents у всего поддерева.
        /// Не меняет родителя — для этого MoveDocumentTypeAsync.
        /// </summary>
        public async Task<DocumentType> UpdateDocumentTypeAsync(DocumentType documentType)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                using var cmd = new MySqlCommand("hubtrade.DocType_Update", conn);
                cmd.CommandType = System.Data.CommandType.StoredProcedure;

                cmd.Parameters.AddWithValue("p_id", documentType.Id);
                cmd.Parameters.AddWithValue("p_name", documentType.Name);
                cmd.Parameters.AddWithValue("p_code", DbNullIfEmpty(documentType.Code));
                cmd.Parameters.AddWithValue("p_form", DbNullIfEmpty(documentType.Form));
                cmd.Parameters.AddWithValue("p_kind_id", DbNullIfZero(documentType.KindId));
                cmd.Parameters.AddWithValue("p_contract_currency_type", DbNullIfZero(documentType.CurrencyType));
                cmd.Parameters.AddWithValue("p_country_currency_id", DbNullIfZero(documentType.CountryCurrencyId));
                cmd.Parameters.AddWithValue("p_data", StructToDb(documentType.Data));
                cmd.Parameters.AddWithValue("p_view_master", DbNullIfEmpty(documentType.ViewMaster));
                cmd.Parameters.AddWithValue("p_view_detail", DbNullIfEmpty(documentType.ViewDetail));
                cmd.Parameters.AddWithValue("p_is_default", documentType.IsDefault);
                cmd.Parameters.AddWithValue("p_is_contract", documentType.IsContract);
                cmd.Parameters.AddWithValue("p_approved_user_id", DbNullIfZero(documentType.Approved?.Id ?? 0));
                cmd.Parameters.AddWithValue("p_approved_by", DbNullIfEmpty(documentType.Approved?.Symbol));
                cmd.Parameters.AddWithValue("p_approved_date", TimestampToDb(documentType.Approved?.Date));
                cmd.Parameters.AddWithValue("p_doc_kind", DbNullIfEmpty(documentType.DocKind));   // учитывается только у типа в корне

                // Процедура возвращает тип в том же виде, что GetByIdAsync (t.*, ParentName)
                using var rdr = await cmd.ExecuteReaderAsync();
                if (await rdr.ReadAsync())
                    return FillDocType(rdr);
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in UpdateDocumentTypeAsync: " + ex.Message);
                throw;
            }
            return null;
        }

        /// <summary>
        /// Перенос типа со всем поддеревом через hubtrade.DocType_Move: процедура проверяет цикл
        /// и пересчитывает ids/Parents поддерева; правила видов проверяет триггер trg_documenttypes_bu.
        /// newParentId = 0 — перенос в корень.
        /// </summary>
        public async Task<DocumentType> MoveDocumentTypeAsync(int id, int newParentId)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                using var cmd = conn.CreateCommand();
                cmd.CommandText = $@"
                    CALL hubtrade.DocType_Move(@DocumentType_Id, @NewParentId);
                    select t.*, p.DocumentType_Name as ParentName
                    from hubtrade.documenttypes t 
                        left join hubtrade.documenttypes p on p.DocumentType_Id = t.ParentId
                    where t.DocumentType_Id = @DocumentType_Id;
                ";
                cmd.Parameters.AddWithValue("DocumentType_Id", id);
                cmd.Parameters.AddWithValue("NewParentId", DbNullIfZero(newParentId));
                using var rdr = await cmd.ExecuteReaderAsync();
                if (await rdr.ReadAsync())
                    return FillDocType(rdr);
                return null;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in MoveDocumentTypeAsync: " + ex.Message);
                throw;
            }
        }

        /// <summary>
        /// Удаление одного типа через hubtrade.DocType_Delete.
        /// false — записи нет. Если тип не удалён (есть подчинённые типы или ссылки из документов) — исключение.
        /// </summary>
        public async Task<bool> DeleteByIdAsync(int id)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();

                using (var check = conn.CreateCommand())
                {
                    check.CommandText = "SELECT COUNT(*) FROM hubtrade.documenttypes WHERE DocumentType_Id = @Id";
                    check.Parameters.AddWithValue("@Id", id);
                    if (Convert.ToInt32(await check.ExecuteScalarAsync()) == 0)
                        return false;
                }

                var undeleted = await DeleteIdsProcedure.ExecuteAsync(conn, "hubtrade.DocType_Delete", new[] { id });
                if (undeleted.Count > 0)
                    throw new InvalidOperationException("Тип документа не удалён: у него есть подчинённые типы или на него ссылаются документы");
                return true;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in DeleteByIdAsync: " + ex.Message);
                throw;
            }
        }

        /// <summary>
        /// Групповое удаление одним вызовом hubtrade.DocType_Delete.
        /// Родитель и его потомки из одного списка удаляются за раз.
        /// Возвращает не удалённые id (причина пока не передаётся).
        /// </summary>
        public async Task<List<UndeletedItem>> DeleteIdsAsync(IEnumerable<int> ids)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                return await DeleteIdsProcedure.ExecuteAsync(conn, "hubtrade.DocType_Delete", ids);
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in DeleteIdsAsync: " + ex.Message);
                throw;
            }
        }

        #endregion

        #region внутренние методы

        private DocumentType FillDocType(DbDataReader rdr)
        {
            DocumentType docType = new DocumentType();
            docType.Id = rdr["DocumentType_id"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["DocumentType_id"]);
            docType.Parent = new Tree();
            docType.Parent.Id = rdr["ParentId"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["ParentId"]);
            docType.Parent.Name = rdr["ParentName"] == DBNull.Value ? "" : rdr["ParentName"].ToString();
            docType.Ids = rdr["Ids"] == DBNull.Value ? "" : rdr["Ids"].ToString() ?? "";
            docType.Parents = rdr["Parents"] == DBNull.Value ? "" : rdr["Parents"].ToString() ?? "";
            docType.Name = rdr["DocumentType_Name"] == DBNull.Value ? "" : rdr["DocumentType_Name"].ToString() ?? "";
            docType.Code = rdr["DocumentType_Code"] == DBNull.Value ? "" : rdr["DocumentType_Code"].ToString() ?? "";
            docType.Form = rdr["DocumentType_Form"] == DBNull.Value ? "" : rdr["DocumentType_Form"].ToString() ?? "";
            docType.CurrencyType = rdr["ContractCurrencyType_id"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["ContractCurrencyType_id"]);
            docType.CountryCurrencyId = rdr["rfr_countryCurr_Id"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["rfr_countryCurr_Id"]);
            docType.ViewMaster = rdr["ViewMaster"] == DBNull.Value ? "" : rdr["ViewMaster"].ToString() ?? "";
            docType.ViewDetail = rdr["ViewDetail"] == DBNull.Value ? "" : rdr["ViewDetail"].ToString() ?? "";

            var _data = MyConvert.JsonToStruct(rdr["DocumentType_Data"] == DBNull.Value ? null : rdr["DocumentType_Data"].ToString());
            docType.Data = _data;
            docType.IsDefault = rdr["DocumentType_IsDefault"] == DBNull.Value ? false : Convert.ToBoolean(rdr["DocumentType_IsDefault"]);
            docType.IsContract = rdr["IsContract"] == DBNull.Value ? false : Convert.ToBoolean(rdr["IsContract"]);
            docType.KindId = rdr["KindId"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["KindId"]);
            docType.BaseTypeId = HasColumn(rdr, "Base_Type_Id") && rdr["Base_Type_Id"] != DBNull.Value
                ? Convert.ToInt32(rdr["Base_Type_Id"]) : 0;
            docType.DocKind = HasColumn(rdr, "Doc_Kind") && rdr["Doc_Kind"] != DBNull.Value
                ? rdr["Doc_Kind"].ToString() ?? "" : "";

            // Утверждение: заполняется, если есть хоть одно из полей, иначе Update затрёт его
            if (rdr["Approved_UserId"] != DBNull.Value || rdr["Approved_By"] != DBNull.Value || rdr["Approved_Date"] != DBNull.Value)
            {
                docType.Approved = new Checked
                {
                    Id = rdr["Approved_UserId"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["Approved_UserId"]),
                    Symbol = rdr["Approved_By"] == DBNull.Value ? "" : rdr["Approved_By"].ToString() ?? "",
                    Date = rdr["Approved_Date"] == DBNull.Value
                        ? null
                        : Timestamp.FromDateTime(DateTime.SpecifyKind(Convert.ToDateTime(rdr["Approved_Date"]), DateTimeKind.Local).ToUniversalTime())
                };
            }

            return docType;

        }

        // 0 — нет ссылки: в БД пишется NULL
        private static object DbNullIfZero(int value) => value == 0 ? DBNull.Value : value;

        private static bool HasColumn(DbDataReader rdr, string name)
        {
            for (int i = 0; i < rdr.FieldCount; i++)
                if (string.Equals(rdr.GetName(i), name, StringComparison.OrdinalIgnoreCase))
                    return true;
            return false;
        }

        // Пустая строка — NULL
        private static object DbNullIfEmpty(string? value) => string.IsNullOrWhiteSpace(value) ? DBNull.Value : value;

        // Struct → JSON-строка; пустая структура — NULL
        private static object StructToDb(Struct? value) =>
            value == null || value.Fields.Count == 0 ? DBNull.Value : value.ToString();

        // Timestamp (UTC) → местное время, как в ContractRepository
        private static object TimestampToDb(Timestamp? value) =>
            value == null ? DBNull.Value : value.ToDateTime().ToLocalTime();

        #endregion
    }
}
