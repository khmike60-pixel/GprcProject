using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.DocumentStatus;
using GrpcCommonNet.Service.Models;
using MySql.Data.MySqlClient;
using System.Data;
using System.Data.Common;

namespace GrpcCommonNet.Service.Repository
{
    /// <summary>
    /// Статусы документов (таблица hubtrade.documentstatuses, процедуры Sql/DocumentStatuses/DocStatus_*).
    /// Новый дочерний тип получает копию статусов и переходов родителя, дальше копии независимы.
    /// У каждого основного типа 6 базовых статусов (по одному на категорию) и дополнительные
    /// статусы с категорией. У представления (ордера) статусы основного типа, со своими названиями.
    /// Переходы задаются для формы типа или представления.
    /// Статус документа (любого вида) — DocStatusProcedures (Doc_GetStatus / Doc_SetStatus / Doc_RevertStatus).
    /// Нарушения правил приходят исключением с текстом из БД.
    /// </summary>
    public class DocumentStatusRepository
    {
        private const int MySqlDuplicateKey = 1062;

        private readonly string _connectionString;
        private readonly ILogger<DocumentStatusRepository> _logger;

        public DocumentStatusRepository(ILogger<DocumentStatusRepository> logger, IConfiguration configuration)
        {
            _logger = logger;
            _connectionString = configuration.GetConnectionString("MySql") ?? "";
        }

        /// <summary>
        /// Статусы типа документа в порядке сортировки (с признаком базового статуса).
        /// Для представления — статусы основного типа с названиями в представлении.
        /// </summary>
        public async Task<List<DocumentStatus>> GetByTypeAsync(int documentTypeId)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                using var cmd = new MySqlCommand("hubtrade.DocStatus_GetByType", conn);
                cmd.CommandType = CommandType.StoredProcedure;
                cmd.Parameters.AddWithValue("p_type_id", documentTypeId);

                var result = new List<DocumentStatus>();
                using var rdr = await cmd.ExecuteReaderAsync();
                while (await rdr.ReadAsync())
                    result.Add(Fill(rdr));
                return result;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in GetByTypeAsync: " + ex.Message);
                throw;
            }
        }

        /// <summary>
        /// Добавляет дополнительный статус типу документа через hubtrade.DocStatus_Create.
        /// Категория (code) обязательна; статус добавляется только этому типу.
        /// </summary>
        public async Task<DocumentStatus?> CreateAsync(DocumentStatus status)
        {
            Validate(status, isNew: true);

            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                using var cmd = new MySqlCommand("hubtrade.DocStatus_Create", conn);
                cmd.CommandType = CommandType.StoredProcedure;
                cmd.Parameters.AddWithValue("p_type_id", status.DocumentTypeId);
                cmd.Parameters.AddWithValue("p_code", status.Code.Trim());
                cmd.Parameters.AddWithValue("p_name", status.Name.Trim());
                cmd.Parameters.AddWithValue("p_short", string.IsNullOrWhiteSpace(status.Short) ? DBNull.Value : status.Short.Trim());
                cmd.Parameters.AddWithValue("p_order", status.Order);
                var pId = cmd.Parameters.Add("p_id", MySqlDbType.Int32);
                pId.Direction = ParameterDirection.Output;

                // Процедура возвращает созданный статус в том же виде, что DocStatus_GetByType
                using var rdr = await cmd.ExecuteReaderAsync();
                return await rdr.ReadAsync() ? Fill(rdr) : null;
            }
            catch (MySqlException ex) when (ex.Number == MySqlDuplicateKey)
            {
                throw new InvalidOperationException("У типа уже есть такой статус", ex);
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in CreateAsync: " + ex.Message);
                throw;
            }
        }

        /// <summary>
        /// Изменяет наименование и краткое наименование статуса через hubtrade.DocStatus_Update.
        /// viewTypeId — представление: название задаётся в нём (пустое — сбрасывается);
        /// 0 — название у типа. Категория, тип и порядок не меняются.
        /// </summary>
        /// <returns>Изменённый статус; null — записи нет.</returns>
        public async Task<DocumentStatus?> UpdateAsync(DocumentStatus status, int viewTypeId = 0)
        {
            if (viewTypeId <= 0)
                Validate(status, isNew: false);

            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                using var cmd = new MySqlCommand("hubtrade.DocStatus_Update", conn);
                cmd.CommandType = CommandType.StoredProcedure;
                cmd.Parameters.AddWithValue("p_id", status.Id);
                cmd.Parameters.AddWithValue("p_view_id", viewTypeId > 0 ? viewTypeId : DBNull.Value);
                cmd.Parameters.AddWithValue("p_name", string.IsNullOrWhiteSpace(status.Name) ? DBNull.Value : status.Name.Trim());
                cmd.Parameters.AddWithValue("p_short", string.IsNullOrWhiteSpace(status.Short) ? DBNull.Value : status.Short.Trim());

                using var rdr = await cmd.ExecuteReaderAsync();
                return await rdr.ReadAsync() ? Fill(rdr) : null;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in UpdateAsync: " + ex.Message);
                throw;
            }
        }

        /// <summary>
        /// Удаление дополнительных статусов одним вызовом hubtrade.DocStatus_Delete.
        /// Базовый статус и статус, который используется документами, не удаляются.
        /// Отсутствующая запись считается удалённой.
        /// </summary>
        /// <returns>Не удалённые id (причина пока не передаётся).</returns>
        public async Task<List<UndeletedItem>> DeleteIdsAsync(IEnumerable<int> ids)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                return await DeleteIdsProcedure.ExecuteAsync(conn, "hubtrade.DocStatus_Delete", ids);
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in DeleteIdsAsync: " + ex.Message);
                throw;
            }
        }

        /// <summary>Переходы из формы типа или представления (hubtrade.DocStatus_GetTransitions).</summary>
        public async Task<List<DocumentStatusTransition>> GetTransitionsAsync(int viewTypeId)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                using var cmd = new MySqlCommand("hubtrade.DocStatus_GetTransitions", conn);
                cmd.CommandType = CommandType.StoredProcedure;
                cmd.Parameters.AddWithValue("p_view_id", viewTypeId);

                var result = new List<DocumentStatusTransition>();
                using var rdr = await cmd.ExecuteReaderAsync();
                while (await rdr.ReadAsync())
                    result.Add(FillTransition(rdr));
                return result;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in GetTransitionsAsync: " + ex.Message);
                throw;
            }
        }

        /// <summary>
        /// Заменяет все переходы из статуса в форме типа или представления через
        /// hubtrade.DocStatus_SetTransitions (одна транзакция). viewTypeId = 0 — тип статуса.
        /// Пустой список — из статуса в этой форме переходов нет. Переходить можно только в другой
        /// статус того же типа. systemStatusIds — какие переходы выполняет только система.
        /// </summary>
        /// <returns>Новые переходы из статуса.</returns>
        public async Task<List<DocumentStatusTransition>> SetTransitionsAsync(int viewTypeId, int fromStatusId,
            IEnumerable<int> toStatusIds, IEnumerable<int>? systemStatusIds = null)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();

                if (viewTypeId <= 0)
                {
                    using var typeCmd = new MySqlCommand(
                        "SELECT DocumentType_id FROM hubtrade.documentstatuses WHERE DocumentStatus_Id = @Id", conn);
                    typeCmd.Parameters.AddWithValue("@Id", fromStatusId);
                    object? value = await typeCmd.ExecuteScalarAsync();
                    if (value == null || value == DBNull.Value)
                        throw new InvalidOperationException("Статус документа не найден");
                    viewTypeId = Convert.ToInt32(value);
                }

                using var cmd = new MySqlCommand("hubtrade.DocStatus_SetTransitions", conn);
                cmd.CommandType = CommandType.StoredProcedure;
                cmd.Parameters.AddWithValue("p_view_id", viewTypeId);
                cmd.Parameters.AddWithValue("p_from_id", fromStatusId);
                // JSON-массивы передаются текстом: MySql.Data не распознаёт JSON в параметрах процедур
                cmd.Parameters.AddWithValue("p_to_ids", "[" + string.Join(",", toStatusIds.Distinct()) + "]");
                cmd.Parameters.AddWithValue("p_system_ids", "[" + string.Join(",", (systemStatusIds ?? Enumerable.Empty<int>()).Distinct()) + "]");

                var result = new List<DocumentStatusTransition>();
                using var rdr = await cmd.ExecuteReaderAsync();
                while (await rdr.ReadAsync())
                    result.Add(FillTransition(rdr));
                return result;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in SetTransitionsAsync: " + ex.Message);
                throw;
            }
        }

        /// <summary>
        /// Перенос статусов и переходов типа в другие типы того же вида (hubtrade.DocStatus_Transfer):
        /// одна транзакция — во все типы или ни в один.
        /// </summary>
        /// <returns>Что изменилось в каждом получателе.</returns>
        public async Task<List<StatusTransferItem>> TransferAsync(int fromTypeId, IEnumerable<int> toTypeIds, bool withNames)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                using var cmd = new MySqlCommand("hubtrade.DocStatus_Transfer", conn);
                cmd.CommandType = CommandType.StoredProcedure;
                cmd.Parameters.AddWithValue("p_from_id", fromTypeId);
                cmd.Parameters.AddWithValue("p_to_ids", string.Join(",", toTypeIds.Distinct()));
                cmd.Parameters.AddWithValue("p_with_names", withNames);

                var result = new List<StatusTransferItem>();
                using var rdr = await cmd.ExecuteReaderAsync();
                while (await rdr.ReadAsync())
                    result.Add(new StatusTransferItem
                    {
                        DocumentTypeId = Convert.ToInt32(rdr["DocumentType_Id"]),
                        DocumentTypeName = rdr["DocumentType_Name"] as string ?? "",
                        Created = Convert.ToInt32(rdr["Created"]),
                        Deleted = Convert.ToInt32(rdr["Deleted"]),
                        Kept = rdr["Kept"] as string ?? ""
                    });
                return result;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in TransferAsync: " + ex.Message);
                throw;
            }
        }

        #region статус документа (любого вида)

        /// <summary>Статус документа реестра в представлении (Doc_GetStatus); viewTypeId = 0 — тип документа.</summary>
        public async Task<DocumentStatusInfo> GetStatusInfoAsync(int documentId, int viewTypeId)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                return await DocStatusProcedures.ReadStatusInfoAsync(conn, documentId, viewTypeId);
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in GetStatusInfoAsync: " + ex.Message);
                throw;
            }
        }

        /// <summary>Перевод документа реестра в другой статус (Doc_SetStatus); статус перечитывается из БД.</summary>
        public async Task<DocumentStatusInfo> SetStatusAsync(SetStatusRequest request, UserData user)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                return await DocStatusProcedures.SetStatusAsync(conn, request, user);
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in SetStatusAsync: " + ex.Message);
                throw;
            }
        }

        /// <summary>Откат последнего перехода статуса документа реестра (Doc_RevertStatus).</summary>
        public async Task<(List<int> Updated, List<int> Deleted)> RevertStatusAsync(RevertStatusRequest request, UserData user)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                return await DocStatusProcedures.RevertStatusAsync(conn, request.DocumentId, request.ExpectedStatusId, request.ExpectedCode, user);
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in RevertStatusAsync: " + ex.Message);
                throw;
            }
        }

        #endregion

        #region внутренние методы

        private static DocumentStatusTransition FillTransition(DbDataReader rdr)
        {
            return new DocumentStatusTransition
            {
                Id = Convert.ToInt32(rdr["Transition_Id"]),
                FromStatusId = Convert.ToInt32(rdr["FromStatus_Id"]),
                ToStatusId = Convert.ToInt32(rdr["ToStatus_Id"]),
                ViewTypeId = HasColumn(rdr, "View_Type_Id") && rdr["View_Type_Id"] != DBNull.Value ? Convert.ToInt32(rdr["View_Type_Id"]) : 0,
                IsSystem = HasColumn(rdr, "Is_System") && rdr["Is_System"] != DBNull.Value && Convert.ToInt32(rdr["Is_System"]) != 0
            };
        }

        private static void Validate(DocumentStatus status, bool isNew)
        {
            if (string.IsNullOrWhiteSpace(status.Name))
                throw new InvalidOperationException("Укажите наименование статуса");
            if (isNew && status.DocumentTypeId <= 0)
                throw new InvalidOperationException("Не указан тип документа");
            if (isNew && string.IsNullOrWhiteSpace(status.Code))
                throw new InvalidOperationException("Укажите категорию статуса");
        }

        private static DocumentStatus Fill(DbDataReader rdr)
        {
            var status = new DocumentStatus
            {
                Id = Convert.ToInt32(rdr["DocumentStatus_Id"]),
                DocumentTypeId = Convert.ToInt32(rdr["DocumentType_Id"]),
                Name = rdr["DocumentStatus_Name"] == DBNull.Value ? "" : rdr["DocumentStatus_Name"].ToString() ?? "",
                Short = rdr["DocumentStatus_Short"] == DBNull.Value ? "" : rdr["DocumentStatus_Short"].ToString() ?? "",
                Order = rdr["DocumentStatus_Order"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["DocumentStatus_Order"]),
                Code = rdr["DocumentStatus_Code"] == DBNull.Value ? "" : rdr["DocumentStatus_Code"].ToString() ?? "",
                IsBase = rdr["IsBase"] != DBNull.Value && Convert.ToInt32(rdr["IsBase"]) != 0
            };
            if (HasColumn(rdr, "Has_View_Name"))
            {
                status.HasViewName = rdr["Has_View_Name"] != DBNull.Value && Convert.ToInt32(rdr["Has_View_Name"]) != 0;
                status.TypeName = rdr["Type_Name"] == DBNull.Value ? "" : rdr["Type_Name"].ToString() ?? "";
                status.TypeShort = rdr["Type_Short"] == DBNull.Value ? "" : rdr["Type_Short"].ToString() ?? "";
            }
            return status;
        }

        private static bool HasColumn(DbDataReader rdr, string name)
        {
            for (int i = 0; i < rdr.FieldCount; i++)
                if (string.Equals(rdr.GetName(i), name, StringComparison.OrdinalIgnoreCase))
                    return true;
            return false;
        }

        #endregion
    }
}
