using GrpcCommonNet.Library.Common;
using MySql.Data.MySqlClient;
using System.Data;
using System.Data.Common;

namespace GrpcCommonNet.Service.Repository
{
    /// <summary>
    /// Статусы документов (таблица cwatis.documentstatuses, процедуры Sql/DocumentStatuses/DocStatus_*).
    /// Новый дочерний тип получает копию статусов родителя, дальше копии независимы.
    /// Базовый статус имеет код (его обрабатывает программа), небазовый — без кода.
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

        /// <summary>Статусы типа документа в порядке сортировки (с признаком базового статуса).</summary>
        public async Task<List<DocumentStatus>> GetByTypeAsync(int documentTypeId)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                using var cmd = new MySqlCommand("cwatis.DocStatus_GetByType", conn);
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
        /// Добавляет статус типу документа через cwatis.DocStatus_Create.
        /// Пустой код — небазовый статус. Базовый статус процедура копирует во все подчинённые типы,
        /// где такого кода ещё нет.
        /// </summary>
        public async Task<DocumentStatus?> CreateAsync(DocumentStatus status)
        {
            Validate(status, isNew: true);

            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                using var cmd = new MySqlCommand("cwatis.DocStatus_Create", conn);
                cmd.CommandType = CommandType.StoredProcedure;
                cmd.Parameters.AddWithValue("p_type_id", status.DocumentTypeId);
                cmd.Parameters.AddWithValue("p_code", string.IsNullOrWhiteSpace(status.Code) ? DBNull.Value : status.Code.Trim());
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
                throw new InvalidOperationException("Статус с таким кодом уже есть у этого типа документа", ex);
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in CreateAsync: " + ex.Message);
                throw;
            }
        }

        /// <summary>
        /// Изменяет наименование и краткое наименование статуса через cwatis.DocStatus_Update.
        /// Код, тип и порядок не меняются; у других типов наименования того же кода не меняются.
        /// </summary>
        /// <returns>Изменённый статус; null — записи нет.</returns>
        public async Task<DocumentStatus?> UpdateAsync(DocumentStatus status)
        {
            Validate(status, isNew: false);

            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                using var cmd = new MySqlCommand("cwatis.DocStatus_Update", conn);
                cmd.CommandType = CommandType.StoredProcedure;
                cmd.Parameters.AddWithValue("p_id", status.Id);
                cmd.Parameters.AddWithValue("p_name", status.Name.Trim());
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
        /// Единственный метод удаления: каждый id — отдельный вызов cwatis.DocStatus_Delete,
        /// чтобы запрет по одному статусу не мешал остальным. Удаляется только статус этого типа,
        /// копии у подчинённых типов остаются. Отсутствующая запись считается удалённой.
        /// </summary>
        /// <returns>Не удалённые id с причиной (сообщение БД).</returns>
        public async Task<List<UndeletedItem>> DeleteIdsAsync(IEnumerable<int> ids)
        {
            try
            {
                var undeleted = new List<UndeletedItem>();

                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();

                foreach (int id in ids.Distinct())
                {
                    try
                    {
                        using var cmd = new MySqlCommand("cwatis.DocStatus_Delete", conn);
                        cmd.CommandType = CommandType.StoredProcedure;
                        cmd.Parameters.AddWithValue("p_id", id);
                        await cmd.ExecuteNonQueryAsync();
                    }
                    catch (MySqlException ex)
                    {
                        undeleted.Add(new UndeletedItem { Id = id, Reason = ex.Message });
                    }
                }

                return undeleted;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in DeleteIdsAsync: " + ex.Message);
                throw;
            }
        }

        /// <summary>Переходы между статусами типа документа (cwatis.DocStatus_GetTransitions).</summary>
        public async Task<List<DocumentStatusTransition>> GetTransitionsAsync(int documentTypeId)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                using var cmd = new MySqlCommand("cwatis.DocStatus_GetTransitions", conn);
                cmd.CommandType = CommandType.StoredProcedure;
                cmd.Parameters.AddWithValue("p_type_id", documentTypeId);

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
        /// Заменяет все переходы из статуса через cwatis.DocStatus_SetTransitions (одна транзакция).
        /// Пустой список — переходов нет, статус финальный. Переходить можно только в другой статус того же типа.
        /// </summary>
        /// <returns>Новые переходы из статуса.</returns>
        public async Task<List<DocumentStatusTransition>> SetTransitionsAsync(int fromStatusId, IEnumerable<int> toStatusIds)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                using var cmd = new MySqlCommand("cwatis.DocStatus_SetTransitions", conn);
                cmd.CommandType = CommandType.StoredProcedure;
                cmd.Parameters.AddWithValue("p_from_id", fromStatusId);
                // JSON-массив передаётся текстом: MySql.Data не распознаёт JSON в параметрах процедур
                cmd.Parameters.AddWithValue("p_to_ids", "[" + string.Join(",", toStatusIds.Distinct()) + "]");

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

        #region внутренние методы

        private static DocumentStatusTransition FillTransition(DbDataReader rdr)
        {
            return new DocumentStatusTransition
            {
                Id = Convert.ToInt32(rdr["Transition_Id"]),
                FromStatusId = Convert.ToInt32(rdr["FromStatus_Id"]),
                ToStatusId = Convert.ToInt32(rdr["ToStatus_Id"])
            };
        }

        private static void Validate(DocumentStatus status, bool isNew)
        {
            if (string.IsNullOrWhiteSpace(status.Name))
                throw new InvalidOperationException("Укажите наименование статуса");
            if (isNew && status.DocumentTypeId <= 0)
                throw new InvalidOperationException("Не указан тип документа");
        }

        private static DocumentStatus Fill(DbDataReader rdr)
        {
            return new DocumentStatus
            {
                Id = Convert.ToInt32(rdr["DocumentStatus_Id"]),
                DocumentTypeId = Convert.ToInt32(rdr["DocumentType_Id"]),
                Name = rdr["DocumentStatus_Name"] == DBNull.Value ? "" : rdr["DocumentStatus_Name"].ToString() ?? "",
                Short = rdr["DocumentStatus_Short"] == DBNull.Value ? "" : rdr["DocumentStatus_Short"].ToString() ?? "",
                Order = rdr["DocumentStatus_Order"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["DocumentStatus_Order"]),
                Code = rdr["DocumentStatus_Code"] == DBNull.Value ? "" : rdr["DocumentStatus_Code"].ToString() ?? "",
                IsBase = rdr["IsBase"] != DBNull.Value && Convert.ToInt32(rdr["IsBase"]) != 0
            };
        }

        #endregion
    }
}
