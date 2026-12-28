using Google.Protobuf.WellKnownTypes;
using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Service.Models;
using MySql.Data.MySqlClient;
using System.Data;
using System.Data.Common;

namespace GrpcCommonNet.Service.Repository
{
    /// <summary>
    /// Статусы документов реестра (hubtrade.doc_registry) — общие для всех видов документов:
    /// Doc_GetStatus, Doc_SetStatus, Doc_RevertStatus. Действия, свойственные виду документа
    /// (ордера, перемещения), выполняют обработчики в БД (Doc__OnStatus).
    /// Статусы передаются по id. Коды (expected_code, to_code) — для совместимости:
    /// код означает базовый статус этой категории у типа документа.
    /// Используется: WhDocumentRepository, DocumentStatusRepository (контракты и прочие документы).
    /// </summary>
    public static class DocStatusProcedures
    {
        /// <summary>Статус документа в представлении (Doc_GetStatus); viewTypeId = 0 — тип документа.</summary>
        public static async Task<DocumentStatusInfo> ReadStatusInfoAsync(MySqlConnection conn, int documentId, int viewTypeId)
        {
            var info = new DocumentStatusInfo { DocumentId = documentId };
            using var cmd = new MySqlCommand("hubtrade.Doc_GetStatus", conn);
            cmd.CommandType = CommandType.StoredProcedure;
            cmd.Parameters.AddWithValue("p_doc_id", documentId);
            cmd.Parameters.AddWithValue("p_view_id", DbNullIfZero(viewTypeId));
            using var rdr = await cmd.ExecuteReaderAsync();

            if (await rdr.ReadAsync())
            {
                info.ViewTypeId = GetInt(rdr, "View_Type_Id");
                info.Current = new DocumentStatus
                {
                    Id = GetInt(rdr, "DocumentStatus_Id"),
                    Code = GetString(rdr, "Status_Code"),
                    Name = GetString(rdr, "Status_Name"),
                    Short = GetString(rdr, "Status_Short")
                };
                info.StatusDate = GetTimestamp(rdr, "Status_Date");
            }

            if (await rdr.NextResultAsync())
            {
                while (await rdr.ReadAsync())
                {
                    var item = new StatusHistoryItem
                    {
                        Id = GetInt(rdr, "History_Id"),
                        To = new DocumentStatus
                        {
                            Id = GetInt(rdr, "To_Status_Id"),
                            Code = GetString(rdr, "To_Code"),
                            Name = GetString(rdr, "To_Name")
                        },
                        StatusDate = GetTimestamp(rdr, "Status_Date"),
                        Reason = GetString(rdr, "Reason"),
                        IsSystem = GetInt(rdr, "Is_System") != 0,
                        Audit = new AuditInfo
                        {
                            CreateAt = GetTimestamp(rdr, "create_at"),
                            CreateBy = GetString(rdr, "create_by"),
                            CreateUserid = GetInt(rdr, "create_userid")
                        }
                    };
                    if (!IsNull(rdr, "From_Status_Id"))
                        item.From = new DocumentStatus
                        {
                            Id = GetInt(rdr, "From_Status_Id"),
                            Code = GetString(rdr, "From_Code"),
                            Name = GetString(rdr, "From_Name")
                        };
                    info.History.Add(item);
                }
            }

            if (await rdr.NextResultAsync())
            {
                while (await rdr.ReadAsync())
                    info.Transitions.Add(new DocumentStatus
                    {
                        Id = GetInt(rdr, "To_Status_Id"),
                        Code = GetString(rdr, "To_Code"),
                        Name = GetString(rdr, "To_Name"),
                        Order = GetInt(rdr, "DocumentStatus_Order")
                    });
            }

            if (await rdr.NextResultAsync())
            {
                while (await rdr.ReadAsync())
                    info.Statuses.Add(new DocumentStatus
                    {
                        Id = GetInt(rdr, "DocumentStatus_Id"),
                        Code = GetString(rdr, "Status_Code"),
                        Name = GetString(rdr, "Status_Name"),
                        Short = GetString(rdr, "Status_Short"),
                        Order = GetInt(rdr, "DocumentStatus_Order"),
                        IsFinal = GetInt(rdr, "Is_Final") != 0
                    });
            }

            return info;
        }

        /// <summary>
        /// Перевод документа в другой статус (Doc_SetStatus) одной транзакцией. Дата приходит в UTC
        /// и передаётся местным временем сервера. Возвращает статус, перечитанный из БД, и связанные
        /// документы (основание и документы по этому документу).
        /// </summary>
        public static async Task<DocumentStatusInfo> SetStatusAsync(MySqlConnection conn, SetStatusRequest request, UserData user)
        {
            if (request.DocumentId <= 0)
                throw new ArgumentException("Не указан документ");

            int expected = await ResolveExpectedAsync(conn, request.DocumentId, request.ExpectedStatusId, request.ExpectedCode);
            int to = request.ToStatusId;
            if (to <= 0)
            {
                if (string.IsNullOrWhiteSpace(request.ToCode))
                    throw new ArgumentException("Не указан новый статус");
                to = await ReadBaseStatusIdAsync(conn, request.DocumentId, request.ToCode.Trim());
            }

            using (var tx = await conn.BeginTransactionAsync(IsolationLevel.ReadCommitted))
            {
                try
                {
                    using var cmd = new MySqlCommand("hubtrade.Doc_SetStatus", conn, tx);
                    cmd.CommandType = CommandType.StoredProcedure;
                    cmd.Parameters.AddWithValue("p_doc_id", request.DocumentId);
                    cmd.Parameters.AddWithValue("p_view_id", DbNullIfZero(request.ViewTypeId));
                    cmd.Parameters.AddWithValue("p_expected_status", expected);
                    cmd.Parameters.AddWithValue("p_to_status", to);
                    cmd.Parameters.AddWithValue("p_date", request.StatusDate == null ? DBNull.Value : request.StatusDate.ToDateTime().ToLocalTime());
                    cmd.Parameters.AddWithValue("p_reason", string.IsNullOrWhiteSpace(request.Reason) ? DBNull.Value : request.Reason);
                    AddUser(cmd, user);
                    await cmd.ExecuteNonQueryAsync();
                    await tx.CommitAsync();
                }
                catch
                {
                    await tx.RollbackAsync();
                    throw;
                }
            }

            var info = await ReadStatusInfoAsync(conn, request.DocumentId, request.ViewTypeId);
            info.LinkedDocumentIds.AddRange(await ReadLinkedIdsAsync(conn, request.DocumentId));
            return info;
        }

        /// <summary>
        /// Откат последнего перехода статуса (Doc_RevertStatus) в транзакции.
        /// Возвращает изменённые (первый — сам документ) и удалённые документы.
        /// </summary>
        public static async Task<(List<int> Updated, List<int> Deleted)> RevertStatusAsync(
            MySqlConnection conn, int documentId, int expectedStatusId, string? expectedCode, UserData user)
        {
            if (documentId <= 0)
                throw new ArgumentException("Не указан документ");

            int expected = await ResolveExpectedAsync(conn, documentId, expectedStatusId, expectedCode);
            var updated = new List<int>();
            var deleted = new List<int>();
            using var tx = await conn.BeginTransactionAsync(IsolationLevel.ReadCommitted);
            try
            {
                using var cmd = new MySqlCommand("hubtrade.Doc_RevertStatus", conn, tx);
                cmd.CommandType = CommandType.StoredProcedure;
                cmd.Parameters.AddWithValue("p_doc_id", documentId);
                cmd.Parameters.AddWithValue("p_expected_status", expected);
                AddUser(cmd, user);
                using (var rdr = await cmd.ExecuteReaderAsync())
                {
                    while (await rdr.ReadAsync())
                    {
                        int id = GetInt(rdr, "Doc_Id");
                        if (GetString(rdr, "Action") == "D") deleted.Add(id);
                        else updated.Add(id);
                    }
                }
                await tx.CommitAsync();
            }
            catch
            {
                await tx.RollbackAsync();
                throw;
            }
            return (updated, deleted);
        }

        /// <summary>
        /// Связанные документы: основание (Basis_Id) и документы по этому документу
        /// (перемещение: приёмка по отгрузке). Смена статуса могла их изменить или создать.
        /// </summary>
        public static async Task<List<int>> ReadLinkedIdsAsync(MySqlConnection conn, int id)
        {
            var ids = new List<int>();
            using var cmd = conn.CreateCommand();
            cmd.CommandText = @"
                SELECT r.Basis_Id AS Id FROM hubtrade.doc_registry r
                 WHERE r.Doc_Id = @Id AND r.Basis_Id IS NOT NULL
                UNION
                SELECT r.Doc_Id FROM hubtrade.doc_registry r
                 WHERE r.Basis_Id = @Id";
            cmd.Parameters.AddWithValue("@Id", id);
            using var rdr = await cmd.ExecuteReaderAsync();
            while (await rdr.ReadAsync())
                ids.Add(Convert.ToInt32(rdr["Id"]));
            return ids;
        }

        public static void AddUser(MySqlCommand cmd, UserData user)
        {
            cmd.Parameters.AddWithValue("p_user_id", int.TryParse(user.UserId, out int uid) && uid > 0 ? uid : DBNull.Value);
            cmd.Parameters.AddWithValue("p_user_by", string.IsNullOrWhiteSpace(user.UserCode) ? DBNull.Value : user.UserCode);
        }

        #region внутренние методы

        // Ожидаемый статус: id из запроса; иначе по коду категории — текущий статус документа,
        // если его категория совпадает (иначе статус уже изменён другим пользователем).
        private static async Task<int> ResolveExpectedAsync(MySqlConnection conn, int documentId, int expectedStatusId, string? expectedCode)
        {
            if (expectedStatusId > 0)
                return expectedStatusId;

            using var cmd = conn.CreateCommand();
            cmd.CommandText = @"
                SELECT r.DocumentStatus_Id, s.DocumentStatus_Code
                  FROM hubtrade.doc_registry r
                  JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
                 WHERE r.Doc_Id = @Id";
            cmd.Parameters.AddWithValue("@Id", documentId);
            using var rdr = await cmd.ExecuteReaderAsync();
            if (!await rdr.ReadAsync())
                throw new InvalidOperationException("Документ не найден");
            int current = GetInt(rdr, "DocumentStatus_Id");
            string code = GetString(rdr, "DocumentStatus_Code");
            if (!string.IsNullOrWhiteSpace(expectedCode) && !string.Equals(code, expectedCode.Trim(), StringComparison.OrdinalIgnoreCase))
                throw new InvalidOperationException("Статус документа изменён другим пользователем. Обновите данные");
            return current;
        }

        // Базовый статус категории code у типа документа
        private static async Task<int> ReadBaseStatusIdAsync(MySqlConnection conn, int documentId, string code)
        {
            using var cmd = conn.CreateCommand();
            cmd.CommandText = @"
                SELECT hubtrade.Doc__BaseStatusId(r.DocumentType_Id, @Code)
                  FROM hubtrade.doc_registry r
                 WHERE r.Doc_Id = @Id";
            cmd.Parameters.AddWithValue("@Id", documentId);
            cmd.Parameters.AddWithValue("@Code", code);
            object? value = await cmd.ExecuteScalarAsync();
            if (value == null || value == DBNull.Value)
                throw new InvalidOperationException("У типа документа нет статуса " + code);
            return Convert.ToInt32(value);
        }

        private static bool IsNull(DbDataReader rdr, string field) => rdr[field] == DBNull.Value;

        private static int GetInt(DbDataReader rdr, string field) =>
            IsNull(rdr, field) ? 0 : Convert.ToInt32(rdr[field]);

        private static string GetString(DbDataReader rdr, string field) =>
            IsNull(rdr, field) ? "" : rdr[field].ToString() ?? "";

        // Даты в БД — местное время сервера
        private static Timestamp? GetTimestamp(DbDataReader rdr, string field) =>
            IsNull(rdr, field)
                ? null
                : Timestamp.FromDateTime(DateTime.SpecifyKind(Convert.ToDateTime(rdr[field]), DateTimeKind.Local).ToUniversalTime());

        private static object DbNullIfZero(int value) => value == 0 ? DBNull.Value : value;

        #endregion
    }
}
