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
                    FROM cwatis.documenttypes t
                        left join cwatis.documenttypes p on p.documenttype_id = t.parentid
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
                using var cmd = new MySqlCommand("cwatis.DocType_GetBranch",conn);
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
                using var cmd = new MySqlCommand("cwatis.DocType_GetChilds", conn);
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
        /// Создание типа через cwatis.DocType_Create: одна транзакция, пути ids/Parents заполняет процедура.
        /// Тип создаётся под любым узлом, код — из запроса.
        /// </summary>
        public async Task<DocumentType> CreateDocumentTypeAsync(DocumentType documentType)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                using var cmd = new MySqlCommand("cwatis.DocType_Create", conn);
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
        /// Изменение типа через cwatis.DocType_Update: одна транзакция; при смене названия
        /// процедура пересчитывает Parents у всего поддерева.
        /// Не меняет родителя — для этого MoveDocumentTypeAsync.
        /// </summary>
        public async Task<DocumentType> UpdateDocumentTypeAsync(DocumentType documentType)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                using var cmd = new MySqlCommand("cwatis.DocType_Update", conn);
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
        /// Перенос типа со всем поддеревом через cwatis.DocType_Move: процедура проверяет цикл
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
                    CALL cwatis.DocType_Move(@DocumentType_Id, @NewParentId);
                    select t.*, p.DocumentType_Name as ParentName
                    from cwatis.documenttypes t 
                        left join cwatis.documenttypes p on p.DocumentType_Id = t.ParentId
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
        /// Удаление типа через cwatis.DocType_Delete.
        /// false — записи нет. Запреты (есть потомки, предопределённый тип, ссылки из документов)
        /// приходят исключением с текстом из БД.
        /// </summary>
        public async Task<bool> DeleteByIdAsync(int id)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                return await DeleteOneAsync(conn, id);
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in DeleteByIdAsync: " + ex.Message);
                throw;
            }
        }

        /// <summary>
        /// Групповое удаление: каждый id — отдельный вызов cwatis.DocType_Delete.
        /// Если в списке есть и родитель, и потомок, порядок не важен: не удалившиеся записи
        /// повторяются, пока есть прогресс. Возвращает не удалённые id с причиной.
        /// </summary>
        public async Task<List<UndeletedItem>> DeleteIdsAsync(IEnumerable<int> ids)
        {
            try
            {
                var pending = ids.Distinct().ToList();
                var reasons = new Dictionary<int, string>();
                if (pending.Count == 0) return new List<UndeletedItem>();

                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();

                bool progress = true;
                while (progress && pending.Count > 0)
                {
                    progress = false;
                    foreach (var id in pending.ToList())
                    {
                        try
                        {
                            // Удалён или уже отсутствует — в список не удалённых не попадает (как раньше)
                            bool deleted = await DeleteOneAsync(conn, id);
                            pending.Remove(id);
                            reasons.Remove(id);
                            if (deleted) progress = true;
                        }
                        catch (MySqlException ex)
                        {
                            reasons[id] = ex.Message;
                        }
                    }
                }

                return pending
                    .Select(id => new UndeletedItem { Id = id, Reason = reasons.TryGetValue(id, out var r) ? r : "" })
                    .ToList();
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

        // Удаление одного типа на открытом соединении. false — записи нет.
        private static async Task<bool> DeleteOneAsync(MySqlConnection conn, int id)
        {
            using (var check = conn.CreateCommand())
            {
                check.CommandText = "SELECT COUNT(*) FROM cwatis.documenttypes WHERE DocumentType_Id = @Id";
                check.Parameters.AddWithValue("@Id", id);
                if (Convert.ToInt32(await check.ExecuteScalarAsync()) == 0)
                    return false;
            }

            using var cmd = new MySqlCommand("cwatis.DocType_Delete", conn);
            cmd.CommandType = System.Data.CommandType.StoredProcedure;
            cmd.Parameters.AddWithValue("p_id", id);
            await cmd.ExecuteNonQueryAsync();
            return true;
        }

        // 0 — нет ссылки: в БД пишется NULL
        private static object DbNullIfZero(int value) => value == 0 ? DBNull.Value : value;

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
