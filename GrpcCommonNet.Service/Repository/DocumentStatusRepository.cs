using GrpcCommonNet.Library.Common;
using MySql.Data.MySqlClient;
using System.Data.Common;

namespace GrpcCommonNet.Service.Repository
{
    /// <summary>
    /// Статусы документов (таблица cwatis.documentstatuses, см. Sql/DocumentStatuses).
    /// Нарушения правил (пустое имя/код, дубль кода у типа) приходят исключением с понятным текстом.
    /// </summary>
    public class DocumentStatusRepository
    {
        private const string SelectSql = @"
            SELECT DocumentStatus_Id, DocumentType_Id, DocumentStatus_Name,
                   DocumentStatus_Short, DocumentStatus_Order, DocumentStatus_Code
              FROM cwatis.documentstatuses";

        private const int MySqlDuplicateKey = 1062;
        private const int MySqlForeignKeyFails = 1452;

        private readonly string _connectionString;
        private readonly ILogger<DocumentStatusRepository> _logger;

        public DocumentStatusRepository(ILogger<DocumentStatusRepository> logger, IConfiguration configuration)
        {
            _logger = logger;
            _connectionString = configuration.GetConnectionString("MySql") ?? "";
        }

        /// <summary>Статусы типа документа в порядке сортировки.</summary>
        public async Task<List<DocumentStatus>> GetByTypeAsync(int documentTypeId)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                using var cmd = conn.CreateCommand();
                cmd.CommandText = SelectSql + @"
                    WHERE DocumentType_Id = @typeId
                    ORDER BY DocumentStatus_Order, DocumentStatus_Id";
                cmd.Parameters.AddWithValue("@typeId", documentTypeId);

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

        public async Task<DocumentStatus?> CreateAsync(DocumentStatus status)
        {
            Validate(status, isNew: true);

            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();

                long newId;
                using (var cmd = conn.CreateCommand())
                {
                    cmd.CommandText = @"
                        INSERT INTO cwatis.documentstatuses
                            (DocumentType_Id, DocumentStatus_Name, DocumentStatus_Short, DocumentStatus_Order, DocumentStatus_Code)
                        VALUES (@typeId, @name, @short, @order, @code)";
                    AddFields(cmd, status);
                    cmd.Parameters.AddWithValue("@typeId", status.DocumentTypeId);

                    await cmd.ExecuteNonQueryAsync();
                    newId = cmd.LastInsertedId;
                }

                return await GetByIdAsync(conn, (int)newId);
            }
            catch (MySqlException ex) when (ex.Number == MySqlDuplicateKey)
            {
                throw new InvalidOperationException("Статус с таким кодом уже есть у этого типа документа", ex);
            }
            catch (MySqlException ex) when (ex.Number == MySqlForeignKeyFails)
            {
                throw new InvalidOperationException("Тип документа не найден", ex);
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in CreateAsync: " + ex.Message);
                throw;
            }
        }

        /// <summary>Изменяет наименование, краткое наименование, порядок и код. Тип документа не меняется.</summary>
        /// <returns>Изменённый статус; null — записи нет.</returns>
        public async Task<DocumentStatus?> UpdateAsync(DocumentStatus status)
        {
            Validate(status, isNew: false);

            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();

                using (var cmd = conn.CreateCommand())
                {
                    cmd.CommandText = @"
                        UPDATE cwatis.documentstatuses
                           SET DocumentStatus_Name  = @name,
                               DocumentStatus_Short = @short,
                               DocumentStatus_Order = @order,
                               DocumentStatus_Code  = @code
                         WHERE DocumentStatus_Id = @id";
                    AddFields(cmd, status);
                    cmd.Parameters.AddWithValue("@id", status.Id);
                    await cmd.ExecuteNonQueryAsync();
                }

                // Нет записи — null: сервис отвечает NotFound
                return await GetByIdAsync(conn, status.Id);
            }
            catch (MySqlException ex) when (ex.Number == MySqlDuplicateKey)
            {
                throw new InvalidOperationException("Статус с таким кодом уже есть у этого типа документа", ex);
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in UpdateAsync: " + ex.Message);
                throw;
            }
        }

        /// <summary>
        /// Единственный метод удаления: каждый id — отдельная команда, чтобы запрет по одному статусу
        /// (например, ссылки из документов) не мешал остальным. Уже отсутствующая запись считается удалённой.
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
                        using var cmd = conn.CreateCommand();
                        cmd.CommandText = "DELETE FROM cwatis.documentstatuses WHERE DocumentStatus_Id = @id";
                        cmd.Parameters.AddWithValue("@id", id);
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

        #region внутренние методы

        private static async Task<DocumentStatus?> GetByIdAsync(MySqlConnection conn, int id)
        {
            using var cmd = conn.CreateCommand();
            cmd.CommandText = SelectSql + " WHERE DocumentStatus_Id = @id";
            cmd.Parameters.AddWithValue("@id", id);

            using var rdr = await cmd.ExecuteReaderAsync();
            return await rdr.ReadAsync() ? Fill(rdr) : null;
        }

        private static void Validate(DocumentStatus status, bool isNew)
        {
            if (string.IsNullOrWhiteSpace(status.Name))
                throw new InvalidOperationException("Укажите наименование статуса");
            if (string.IsNullOrWhiteSpace(status.Code))
                throw new InvalidOperationException("Укажите код статуса");
            if (isNew && status.DocumentTypeId <= 0)
                throw new InvalidOperationException("Не указан тип документа");
        }

        private static void AddFields(MySqlCommand cmd, DocumentStatus status)
        {
            cmd.Parameters.AddWithValue("@name", status.Name.Trim());
            cmd.Parameters.AddWithValue("@short", string.IsNullOrWhiteSpace(status.Short) ? DBNull.Value : status.Short.Trim());
            cmd.Parameters.AddWithValue("@order", status.Order);
            cmd.Parameters.AddWithValue("@code", status.Code.Trim());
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
                Code = rdr["DocumentStatus_Code"] == DBNull.Value ? "" : rdr["DocumentStatus_Code"].ToString() ?? ""
            };
        }

        #endregion
    }
}
