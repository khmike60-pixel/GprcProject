using Google.Protobuf;
using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.Permission;
using GrpcCommonNet.Service.Models;
using GrpcCommonNet.Service.Utils;
using MySql.Data.MySqlClient;
using Org.BouncyCastle.Asn1.Ocsp;
using System.Data;
using System.Data.Common;
using System.Xml.Linq;
using static Google.Protobuf.Reflection.SourceCodeInfo.Types;

namespace GrpcCommonNet.Service.Repository
{
    public class PermissionRepository
    {
        private readonly string _connectionString;
        private readonly ILogger<PermissionRepository> _logger;
        private readonly PermissionDbSources _dbSources;
        private readonly PermissionSubjects _subjects;

        public PermissionRepository(ILogger<PermissionRepository> logger, IConfiguration configuration)
        {
            _logger = logger;
            _connectionString = configuration.GetConnectionString("MySql");

        }

        public async Task<Permission> GetPermissionAsync(GetPermissionRequest request, UserData userData)
        {
            bool hasInLocalDb = false;
            try
            {
                string name = request.ObjectName;
                PermissionDbSources db = request.DbSources;
                string localDb = db.LocalDbName;
                string globalDb = db.GlobalDbName;

                if (string.IsNullOrEmpty(name)) return null;

                Permission permission = new();

                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();

                // Ищем в локальных  правах
                using (MySqlCommand command = new MySqlCommand($"{localDb}.GetRightValue", conn))
                {
                    command.CommandType = CommandType.StoredProcedure;
                    command.Parameters.AddWithValue("@_SubjectId", request.Subjects.LocalSubjectId);
                    command.Parameters.AddWithValue("@_ObjectName", request.ObjectName);

                    using (var rdr = await command.ExecuteReaderAsync())
                    {
                        if (await rdr.ReadAsync())
                        {
                            permission = FillPermission(rdr);
                            hasInLocalDb = true;
                        }
                    }
                }

                if (hasInLocalDb) return permission;

                // Ищем в глобальнгых правах

                using (MySqlCommand command = new MySqlCommand($"{globalDb}.GetRightValue", conn))
                {
                    command.CommandType = CommandType.StoredProcedure;
                    command.Parameters.AddWithValue("@_SubjectId", request.Subjects.GlobalSubjectId);
                    command.Parameters.AddWithValue("@_ObjectName", request.ObjectName);

                    using (var rdr = await command.ExecuteReaderAsync())
                    {
                        if (await rdr.ReadAsync())
                        {
                            permission = FillPermission(rdr);
                        }
                    }
                }

                return permission;
            }
            catch (Exception ex)
            {
                throw new Exception("Ошибка в GetPermissionAsync: " + ex.Message);
            }
        }

        #region Объекты прав
        public async Task<List<RightObject>> GetRightObjectsAsync(GetRightObjectsRequest request, UserData userData)
        {
            try
            {
                List<RightObject> rights = new();
                string dbName = request.DbType == Library.Permission.DbType.DbLocal?
                    request.DbSources.LocalDbName: request.DbSources.GlobalDbName;

                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();

                using (MySqlCommand command = new MySqlCommand($"{dbName}.GetRightObjects", conn))
                {
                    command.CommandType = CommandType.StoredProcedure;

                    using (var rdr = await command.ExecuteReaderAsync())
                    {
                        while(await rdr.ReadAsync())
                        {
                            if (request.FieldMask == null || request.FieldMask.Paths.Count == 0)
                                rights.Add(FillRightObject(rdr));
                            else
                            {
                                RightObject right = new RightObject();
                                request.FieldMask.Merge(FillRightObject(rdr), right);
                                rights.Add(right);
                            }
                        }
                    }
                }
                return rights;
            }
            catch (Exception ex)
            {
                throw new Exception("Ошибка в GetRightObjects: " + ex.Message);
            }
        }

        public async Task<RightObject> AddRightObjectAsync(RightObjectRequest request, UserData userData)
        {
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();

            using var command = RightObjectCommand(conn, request.DbType, request.DbSources, "AddRightObject");
            command.Parameters.AddWithValue("_ParentId", request.RightObject.Parent?.Id ?? 0);
            command.Parameters.AddWithValue("_Name", request.RightObject.Name);
            command.Parameters.AddWithValue("_Code", request.RightObject.Code);

            try
            {
                using var rdr = await command.ExecuteReaderAsync();
                if (!await rdr.ReadAsync()) throw new InvalidOperationException("Объект права не добавлен");
                return FillRightObject(rdr);
            }
            catch (MySqlException ex) when (ex.Number == MySqlDuplicateKey)
            {
                throw new InvalidOperationException(DuplicateRightObject, ex);
            }
        }

        /// <summary>Имя, код и признак проверки / утверждения. Возвращает сохранённый объект.</summary>
        public async Task<RightObject> EditRightObjectAsync(RightObjectRequest request, UserData userData)
        {
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();

            using var command = RightObjectCommand(conn, request.DbType, request.DbSources, "EditRightObject");
            command.Parameters.AddWithValue("_Id", request.RightObject.Id);
            command.Parameters.AddWithValue("_ParentId", request.RightObject.Parent?.Id ?? 0);
            command.Parameters.AddWithValue("_Name", request.RightObject.Name);
            command.Parameters.AddWithValue("_Code", request.RightObject.Code);
            command.Parameters.AddWithValue("_CheckAndApproveEnable", request.RightObject.CheckAndApproveEnable);

            try
            {
                await command.ExecuteNonQueryAsync();       // процедура не возвращает набор
                return request.RightObject;
            }
            catch (MySqlException ex) when (ex.Number == MySqlDuplicateKey)
            {
                throw new InvalidOperationException(DuplicateRightObject, ex);
            }
        }

        /// <summary>Удаляет объект права. С потомками или с правами у ролей — отказ.</summary>
        public async Task DeleteRightObjectAsync(DeleteRightObjectRequest request, UserData userData)
        {
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();

            if (await RightObjectFlagAsync(conn, request.DbType, request.DbSources, "IsRightObjectHasChilds", request.Id))
                throw new InvalidOperationException("У объекта есть вложенные объекты. Сначала удалите или перенесите их.");
            if (await RightObjectFlagAsync(conn, request.DbType, request.DbSources, "IsRightObjectHasForeignKey", request.Id))
                throw new InvalidOperationException("Объект используется в ролях. Сначала снимите это право у ролей.");

            using var command = new MySqlCommand($"{RightsDb(request.DbType, request.DbSources)}.DeleteRightObject", conn)
            {
                CommandType = CommandType.StoredProcedure
            };
            command.Parameters.AddWithValue("_Id", request.Id);
            await command.ExecuteNonQueryAsync();
        }

        /// <summary>Переносит объект права вместе с потомками; ParentId = 0 — в корень.</summary>
        public async Task MoveRightObjectAsync(MoveRightObjectRequest request, UserData userData)
        {
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();

            using var command = RightObjectCommand(conn, request.DbType, request.DbSources, "MoveRightObject");
            command.Parameters.AddWithValue("_Id", request.Id);
            command.Parameters.AddWithValue("_ParentId", request.ParentId);

            try
            {
                await command.ExecuteNonQueryAsync();
            }
            catch (MySqlException ex) when (ex.Number == MySqlDuplicateKey)
            {
                throw new InvalidOperationException("У нового родителя уже есть объект с таким именем", ex);
            }
        }

        public async Task<bool> IsRightObjectNameExistsAsync(IsRightObjectNameExistsRequest request, UserData userData)
        {
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();
            return await RightObjectFlagAsync(conn, request.DbType, request.DbSources,
                "IsRightObjectNameExists", request.Name, request.ExcludeId);
        }

        public async Task<bool> IsRightObjectCodeExistsAsync(IsRightObjectCodeExistsRequest request, UserData userData)
        {
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();
            return await RightObjectFlagAsync(conn, request.DbType, request.DbSources,
                "IsRightObjectCodeExists", request.Code, request.ExcludeId);
        }

        public async Task<bool> IsRightObjectHasForeignKeyAsync(IsRightObjectHasForeignKeyRequest request, UserData userData)
        {
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();
            return await RightObjectFlagAsync(conn, request.DbType, request.DbSources, "IsRightObjectHasForeignKey", request.Id);
        }

        public async Task<bool> IsRightObjectHasChildsAsync(IsRightObjectHasChildsRequest request, UserData userData)
        {
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();
            return await RightObjectFlagAsync(conn, request.DbType, request.DbSources, "IsRightObjectHasChilds", request.Id);
        }

        private const int MySqlDuplicateKey = 1062;
        private const string DuplicateRightObject = "Объект права с таким именем или кодом уже есть";

        private static string RightsDb(Library.Permission.DbType dbType, PermissionDbSources sources) =>
            dbType == Library.Permission.DbType.DbLocal ? sources.LocalDbName : sources.GlobalDbName;

        private const string GlobalDb = "global_db";

        /// <summary>
        /// Процедура набора прав. У глобальных прав правка идёт процедурами hubtrade.Global_…: одноимённые
        /// процедуры global_db используют другие программы, и устроены они иначе.
        /// </summary>
        private static string ProcedureName(string dbName, string procedure) =>
            dbName == GlobalDb ? $"{UserRightsDb}.Global_{procedure}" : $"{dbName}.{procedure}";

        private static MySqlCommand RightObjectCommand(MySqlConnection conn, Library.Permission.DbType dbType,
            PermissionDbSources sources, string procedure) =>
            new(ProcedureName(RightsDb(dbType, sources), procedure), conn) { CommandType = CommandType.StoredProcedure };

        /// <summary>Вызов функции-проверки (0 или 1) с параметрами по порядку.</summary>
        private static async Task<bool> RightObjectFlagAsync(MySqlConnection conn, Library.Permission.DbType dbType,
            PermissionDbSources sources, string function, params object[] args)
        {
            string names = string.Join(", ", args.Select((_, i) => $"@p{i}"));
            using var command = new MySqlCommand($"SELECT {RightsDb(dbType, sources)}.{function}({names})", conn);
            for (int i = 0; i < args.Length; i++) command.Parameters.AddWithValue($"@p{i}", args[i]);
            return Convert.ToBoolean(await command.ExecuteScalarAsync());
        }

        #endregion

        #region Роли

        public async Task<List<Role>> GetRolesAsync(GetRolesRequest request, UserData userData)
        {
            try
            {
                List<Role> roles = new List<Role>();
                string dbName = request.DbName;

                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();

                using (MySqlCommand command = new MySqlCommand($"{dbName}.GetRoles", conn))
                {
                    command.CommandType = CommandType.StoredProcedure;

                    using (var rdr = await command.ExecuteReaderAsync())
                    {
                        while (await rdr.ReadAsync())
                        {
                            roles.Add(FillRole(rdr));
                        }
                    }
                }
                return roles;
            }
            catch (Exception ex)
            {
                throw new Exception("Ошибка в GetRolesAsync: " + ex.Message);
            }
        }

        /// <summary>Новая роль; без наименования база даёт «Новая роль N».</summary>
        public Task<Role> AddRoleAsync(RoleRequest request, UserData userData) =>
            RoleCommandAsync(ProcedureName(request.DbName, "AddNewRole"), ("_Name", request.Role?.Name ?? string.Empty));

        /// <summary>Наименование, признак «по умолчанию» и отметки «проверено» и «утверждено».</summary>
        public Task<Role> EditRoleAsync(RoleRequest request, UserData userData) =>
            RoleCommandAsync(ProcedureName(request.DbName, "EditRole"),
                ("_Id", request.Role.Id),
                ("_Name", request.Role.Name),
                ("_IsDefault", request.Role.Default),
                ("_IsChecked", request.Role.Checked),
                ("_IsApproved", request.Role.Approved),
                ("_UserId", userData.UserId));

        /// <summary>Копия роли со всеми её правами.</summary>
        public Task<Role> DuplicateRoleAsync(DuplicateRoleRequest request, UserData userData) =>
            RoleCommandAsync(ProcedureName(request.DbName, "DuplicateRole"), ("_Id", request.SourceRole.Id));

        /// <summary>Удаляет роль. Проверенную, утверждённую и назначенную пользователям база не удалит.</summary>
        public async Task DeleteRoleAsync(DeleteRoleRequest request, UserData userData)
        {
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();
            foreach (int id in request.Ids)
            {
                using var command = new MySqlCommand(ProcedureName(request.DbName, "DeleteRole"), conn) { CommandType = CommandType.StoredProcedure };
                command.Parameters.AddWithValue("_Id", id);
                await command.ExecuteNonQueryAsync();
            }
        }

        /// <summary>Дерево объектов прав со значениями роли.</summary>
        public async Task<RightsOfRole> GetRoleRightsAsync(GetRoleRightsRequest request, UserData userData)
        {
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();

            using var command = new MySqlCommand(ProcedureName(request.DbName, "GetRoleRights"), conn) { CommandType = CommandType.StoredProcedure };
            command.Parameters.AddWithValue("_Id", request.RoleId);
            command.Parameters.AddWithValue("_RightObjectId", DBNull.Value);

            var result = new RightsOfRole { Id = request.RoleId, Role = new Role { Id = request.RoleId } };
            using var rdr = await command.ExecuteReaderAsync();
            while (await rdr.ReadAsync()) result.Rights.Add(FillRoleRight(rdr));
            return result;
        }

        /// <summary>Меняет право роли. Возвращает роль (отметки сняты) и права объекта с вложенными.</summary>
        public async Task<RightsOfRole> SetRoleRightAsync(SetRoleRightRequest request, UserData userData)
        {
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();

            using var command = new MySqlCommand(ProcedureName(request.DbName, "EditRoleRight"), conn) { CommandType = CommandType.StoredProcedure };
            command.Parameters.AddWithValue("_RoleId", request.RoleId);
            command.Parameters.AddWithValue("_RightId", request.Right.Right.Id);
            command.Parameters.AddWithValue("_Value", (int)request.Right.Value.Value * 10);     // в базе 0, 10, 20, 30
            command.Parameters.AddWithValue("_CheckValue", request.Right.Value.CanCheck);
            command.Parameters.AddWithValue("_ApproveValue", request.Right.Value.CanApprove);
            command.Parameters.AddWithValue("_WithNested", request.WithNested);

            var result = new RightsOfRole { Id = request.RoleId };
            using var rdr = await command.ExecuteReaderAsync();
            if (await rdr.ReadAsync()) result.Role = FillRole(rdr);
            if (await rdr.NextResultAsync())
                while (await rdr.ReadAsync()) result.Rights.Add(FillRoleRight(rdr));
            return result;
        }

        /// <summary>Процедура, которая возвращает запись роли.</summary>
        private async Task<Role> RoleCommandAsync(string procedure, params (string Name, object Value)[] parameters)
        {
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();

            using var command = new MySqlCommand(procedure, conn) { CommandType = CommandType.StoredProcedure };
            foreach (var (name, value) in parameters) command.Parameters.AddWithValue(name, value);

            try
            {
                using var rdr = await command.ExecuteReaderAsync();
                if (!await rdr.ReadAsync()) throw new InvalidOperationException("Роль не сохранена");
                return FillRole(rdr);
            }
            catch (MySqlException ex) when (ex.Number == MySqlDuplicateKey)
            {
                throw new InvalidOperationException("Роль с таким наименованием уже есть", ex);
            }
        }

        #endregion


        #region Субъекты

        /// <summary>
        /// Субъекты. В локальных правах — пользователь + склад + своя организация, в глобальных — только
        /// пользователь (склад и организация пустые).
        /// </summary>
        public async Task<List<Subject>> GetListSubjectAsync(ListSubjectRequest request, UserData userData)
        {
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();
            using var command = Procedure(conn, request.DbName, "GetSubjects", ("_Id", DBNull.Value));

            var subjects = new List<Subject>();
            using var rdr = await command.ExecuteReaderAsync();
            while (await rdr.ReadAsync()) subjects.Add(FillSubject(rdr));
            return subjects;
        }

        /// <summary>Списки для формы субъекта: пользователи, склады с городами, свои организации.</summary>
        public async Task<SubjectSourcesResponse> GetSubjectSourcesAsync(ListSubjectRequest request, UserData userData)
        {
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();
            using var command = Procedure(conn, request.DbName, "GetSubjectSources");

            var sources = new SubjectSourcesResponse();
            using var rdr = await command.ExecuteReaderAsync();
            foreach (var list in new[] { sources.Users, sources.Locations, sources.OurCompanies })
            {
                while (await rdr.ReadAsync())
                    list.Add(new SubjectSource
                    {
                        Id = Convert.ToInt32(rdr["id"]),
                        Name = rdr["name"].ToString(),
                        Note = rdr["note"].ToString()
                    });
                await rdr.NextResultAsync();
            }
            return sources;
        }

        /// <summary>Создаёт (Id = 0) или меняет субъект. Возвращает его запись.</summary>
        public async Task<Subject> SaveSubjectAsync(SaveSubjectRequest request, UserData userData)
        {
            bool isGlobal = request.DbName == GlobalDb;
            try
            {
                if (isGlobal)
                    return await SubjectCommandAsync(request.DbName, "SaveSubject",
                        ("_Id", request.Subject.Id),
                        ("_UserId", request.Subject.User?.Id ?? 0),
                        ("_IsAdmin", request.Subject.IsAdmin),
                        ("_CopyFromId", request.CopyFromId));

                return await SubjectCommandAsync(request.DbName, "SaveSubject",
                    ("_Id", request.Subject.Id),
                    ("_UserId", request.Subject.User?.Id ?? 0),
                    ("_LocationId", request.Subject.LocationId),
                    ("_OurCompanyId", request.Subject.OurCompanyId),
                    ("_IsAdmin", request.Subject.IsAdmin),
                    ("_CopyFromId", request.CopyFromId));
            }
            catch (MySqlException ex) when (ex.Number == MySqlDuplicateKey)
            {
                throw new InvalidOperationException(isGlobal
                    ? "У пользователя уже есть субъект глобальных прав"
                    : "У пользователя уже есть субъект с этим складом и организацией", ex);
            }
        }

        /// <summary>Меняет склад и (или) свою организацию у нескольких субъектов — у всех или ни у одного.</summary>
        public async Task<List<Subject>> SetSubjectsScopeAsync(SetSubjectsScopeRequest request, UserData userData)
        {
            var ids = request.Ids.ToHashSet();
            var subjects = new List<Subject>();
            if (ids.Count == 0) return subjects;

            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();
            using var command = Procedure(conn, request.DbName, "SetSubjectsScope",
                ("_Ids", System.Text.Json.JsonSerializer.Serialize(ids)),
                ("_LocationId", request.SetLocation ? request.LocationId : DBNull.Value),
                ("_OurCompanyId", request.SetOurCompany ? request.OurCompanyId : DBNull.Value));
            using var rdr = await command.ExecuteReaderAsync();
            while (await rdr.ReadAsync())
            {
                Subject subject = FillSubject(rdr);
                if (ids.Contains(subject.Id)) subjects.Add(subject);
            }
            return subjects;
        }

        /// <summary>Удаляет субъект вместе с назначенными ему ролями.</summary>
        public async Task DeleteSubjectAsync(SubjectRequest request, UserData userData)
        {
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();
            using var command = Procedure(conn, request.DbName, "DeleteSubject", ("_Id", request.Id));
            await command.ExecuteNonQueryAsync();
        }

        /// <summary>Все роли с признаком, назначена ли роль субъекту.</summary>
        public async Task<List<SubjectRole>> GetSubjectRolesAsync(SubjectRequest request, UserData userData)
        {
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();
            using var command = Procedure(conn, request.DbName, "GetSubjectRoles", ("_Id", request.Id));

            var roles = new List<SubjectRole>();
            using var rdr = await command.ExecuteReaderAsync();
            while (await rdr.ReadAsync())
                roles.Add(new SubjectRole { Role = FillRole(rdr), IsAssigned = Convert.ToBoolean(rdr["IsAssigned"]) });
            return roles;
        }

        /// <summary>Назначает субъекту роль или снимает её. Возвращает запись субъекта.</summary>
        public Task<Subject> SetSubjectRoleAsync(SetSubjectRoleRequest request, UserData userData) =>
            SubjectCommandAsync(request.DbName, "SetSubjectRole",
                ("_SubjectId", request.SubjectId),
                ("_RoleId", request.RoleId),
                ("_Assigned", request.IsAssigned));

        /// <summary>Итоговые права субъекта по всем его ролям.</summary>
        public async Task<RightsOfRole> GetSubjectRightsAsync(SubjectRequest request, UserData userData)
        {
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();
            using var command = Procedure(conn, request.DbName, "GetSubjectRights", ("_Id", request.Id));

            var result = new RightsOfRole { Id = request.Id };
            using var rdr = await command.ExecuteReaderAsync();
            while (await rdr.ReadAsync()) result.Rights.Add(FillRoleRight(rdr));
            return result;
        }

        /// <summary>Процедура, которая возвращает запись субъекта.</summary>
        private async Task<Subject> SubjectCommandAsync(string dbName, string procedure, params (string Name, object Value)[] parameters)
        {
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();
            using var command = Procedure(conn, dbName, procedure, parameters);
            using var rdr = await command.ExecuteReaderAsync();
            if (!await rdr.ReadAsync()) throw new InvalidOperationException("Субъект не сохранён");
            return FillSubject(rdr);
        }

        private static MySqlCommand Procedure(MySqlConnection conn, string dbName, string procedure,
            params (string Name, object Value)[] parameters)
        {
            var command = new MySqlCommand(ProcedureName(dbName, procedure), conn) { CommandType = CommandType.StoredProcedure };
            foreach (var (name, value) in parameters) command.Parameters.AddWithValue(name, value);
            return command;
        }

        #endregion

        #region Права пользователя

        // Права этого приложения; глобальные процедура читает сама
        private const string UserRightsDb = "hubtrade";

        /// <summary>Права пользователя на объекты: наибольшие по всем его субъектам.</summary>
        public async Task<List<UserRight>> GetUserRightsAsync(IEnumerable<string> codes, UserData userData)
        {
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();
            using var command = Procedure(conn, UserRightsDb, "GetUserRights",
                ("_UserId", UserIdOf(userData)),
                ("_Codes", System.Text.Json.JsonSerializer.Serialize(codes.Distinct())));
            return await ReadRightsAsync(command, "Code", hasChecks: true);
        }

        /// <summary>Права пользователя на документ по его складу и организации; строка с пустым кодом — раздел.</summary>
        public async Task<List<UserRight>> GetDocumentRightsAsync(DocumentRightsRequest request, UserData userData)
        {
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();
            using var command = Procedure(conn, UserRightsDb, "GetDocumentRights",
                ("_UserId", UserIdOf(userData)),
                ("_TypeCode", request.TypeCode),
                ("_LocationFromId", request.LocationFromId),
                ("_LocationToId", request.LocationToId),
                ("_ContragentFromId", request.ContragentFromId),
                ("_ContragentToId", request.ContragentToId));
            return await ReadRightsAsync(command, "Action");
        }

        /// <summary>Склады, на которых у пользователя есть право value на объект code.</summary>
        public async Task<List<int>> GetAllowedWarehousesAsync(string code, int value, UserData userData)
        {
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();
            return await AllowedWarehouses.ReadAsync(conn, userData, code, value);
        }

        private static async Task<List<UserRight>> ReadRightsAsync(MySqlCommand command, string codeColumn, bool hasChecks = false)
        {
            var rights = new List<UserRight>();
            using var rdr = await command.ExecuteReaderAsync();
            while (await rdr.ReadAsync())
                rights.Add(new UserRight
                {
                    Code = Convert.ToString(rdr[codeColumn]) ?? "",
                    Value = Convert.ToInt32(rdr["Right_Value"]),
                    CanCheck = hasChecks && Convert.ToBoolean(rdr["CanCheck"]),
                    CanApprove = hasChecks && Convert.ToBoolean(rdr["CanApprove"])
                });
            return rights;
        }

        /// <summary>Пользователь из токена; не определён — 0 (прав нет).</summary>
        private static int UserIdOf(UserData userData) => int.TryParse(userData.UserId, out int id) ? id : 0;

        #endregion

        public async Task<int> GetSubjectsAsync(GetSubjectsRequest request, UserData userData)
        {
            try
            {
                List<Subject> subjects = new List<Subject>();
                int user_id = request.User?.Id == null ? Convert.ToInt32(userData.UserId) : request.User.Id; 
                
                if (request.User == null) request.User = new();
                request.User.Id = user_id;

                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();

                using (MySqlCommand command = new MySqlCommand($"{request.DbName}.GetSubjectId", conn))
                {
                    command.CommandType = CommandType.StoredProcedure;
                    command.Parameters.AddWithValue("_UserId", user_id);

                    var returnParam = new MySqlParameter("@returnVal", MySqlDbType.Int32)
                    {
                        Direction = System.Data.ParameterDirection.ReturnValue
                    };
                    command.Parameters.Add(returnParam);

                    command.ExecuteNonQuery();
                    return returnParam.Value == DBNull.Value? 0: Convert.ToInt32(returnParam.Value);
                }
            }
            catch (Exception ex)
            {
                throw new Exception("Ошибка в GetSubjectsAsync: " + ex.Message);
            }
        }

        public async Task<List<RightValueValue>> GetRightValuesAsync(GetRightValuesRequest request, UserData userData)
        {
            try
            {
                List<RightValueValue> rightValueValues = new List<RightValueValue>();

                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();

                using (MySqlCommand command = new MySqlCommand($"{request.DbName}.GetRightValues", conn))
                {
                    command.CommandType = CommandType.StoredProcedure;
                    command.ExecuteNonQuery();

                    using (var rdr = await command.ExecuteReaderAsync())
                    {
                        while(await rdr.ReadAsync())
                        {
                            rightValueValues.Add(
                                new RightValueValue
                                {
                                    Name = rdr["Right_Values_ValueDisplayName"].ToString(),
                                    Value = rdr["Right_Values_Value"] == DBNull.Value ? PermissionValue.None :
                                        Convert.ToInt32(rdr["Right_Values_Value"]) == 10 ? PermissionValue.View :
                                        Convert.ToInt32(rdr["Right_Values_Value"]) == 20 ? PermissionValue.Select :
                                        Convert.ToInt32(rdr["Right_Values_Value"]) == 30 ? PermissionValue.Edit :
                                        PermissionValue.None
                                });
                        }
                    }
                }
                return rightValueValues;
            }
            catch (Exception ex)
            {
                throw new Exception("Ошибка в GetRightValuesAsync: " + ex.Message);
            }
        }


        #region Технические меттоды (mapping)
        private RightObject FillRightObject(DbDataReader rdr)
        {
            RightObject right = new RightObject();
            try
            {
                right.Id = rdr["Right_Object_Id"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["Right_Object_Id"]);
                right.Name = rdr["Right_Object_Name"].ToString();
                right.Ids = rdr["Right_Object_ParentIds"].ToString();
                right.Names = rdr["Right_Object_PathCode"].ToString();
                right.Parent = new RightObject()
                {
                    Id = rdr["Right_Object_ParentId"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["Right_Object_ParentId"])
                };
                right.Code = rdr["Right_Object_Code"].ToString();
                right.IsGroup = Convert.ToBoolean(rdr["Right_Object_IsGroup"]);
                right.CheckAndApproveEnable = Convert.ToBoolean(rdr["Right_Object_CheckAndApproveEnable"]);
            }
            catch (DbException ex) {
                throw new Exception("Ошибка в FillRightObject: " + ex.Message);
            }
            return right;
        }

        private Role FillRole(DbDataReader rdr)
        {
            Role role = new Role();
            if (MyMethod.HasColumn(rdr, "Role_Id")) { role.Id = rdr["Role_Id"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["Role_Id"]); }
            if (MyMethod.HasColumn(rdr, "Role_Name")) { role.Name = rdr["Role_Name"].ToString(); }
            if (MyMethod.HasColumn(rdr, "Role_Default")) { role.Default = Convert.ToBoolean(rdr["Role_Default"]); }
            if(MyMethod.HasColumn(rdr, "Role_Checked")) { role.Checked = Convert.ToBoolean(rdr["Role_Checked"]); }
            if (MyMethod.HasColumn(rdr, "Role_Approved")) { role.Approved = Convert.ToBoolean(rdr["Role_Approved"]); }
            if(MyMethod.HasColumn(rdr, "Role_CheckedBy")) { role.CheckBy = rdr["Role_CheckedBy"].ToString(); }
            if (MyMethod.HasColumn(rdr, "Role_ApprovedBy")) { role.ApproveBy = rdr["Role_ApprovedBy"].ToString(); }

            return role;
        }

        private RightValue FillRoleRight(DbDataReader rdr)
        {
            RightObject right = FillRightObject(rdr);
            right.IsAction = Convert.ToBoolean(rdr["Right_Object_IsAction"]);
            return new RightValue
            {
                Right = right,
                Value = new Permission
                {
                    Value = (PermissionValue)(Convert.ToInt32(rdr["Value"]) / 10),      // в базе 0, 10, 20, 30
                    CanCheck = Convert.ToBoolean(rdr["CheckValue"]),
                    CanApprove = Convert.ToBoolean(rdr["ApproveValue"])
                }
            };
        }

        private Permission FillPermission(DbDataReader rdr)
        {
            try
            {
                Permission permission = new();
                // Значение
                int intValue = rdr["value"] == DBNull.Value ? 0 : Convert.ToInt16(rdr["value"]);
                permission.Value =
                    intValue == 0 ? PermissionValue.None :
                    intValue == 10 ? PermissionValue.View :
                    intValue == 20 ? PermissionValue.Select :
                    intValue == 30 ? PermissionValue.Edit :
                    PermissionValue.None;

                // Признак проверки
                permission.CanCheck = rdr["CanCheck"] == DBNull.Value ? false : true;

                // Признак  утверждения
                permission.CanApprove = rdr["CanApprove"] == DBNull.Value ? false : true;

                // Признак суперпользователя
                permission.IsAdmin = rdr["IsAdmin"] == DBNull.Value ? false : true;

                return permission;
            }
            catch (Exception ex)
            {
                throw new Exception(ex.Message);
            }
        }

        private Subject FillSubject(DbDataReader rdr)
        {
            int Int(string column) => rdr[column] == DBNull.Value ? 0 : Convert.ToInt32(rdr[column]);

            return new Subject
            {
                Id = Int("Subject_Id"),
                IsAdmin = Int("Subject_IsAdmin") == 1,
                LocationId = Int("Location_Id"),
                LocationName = rdr["LocationName"].ToString(),
                OurCompanyId = Int("OurCompany_Id"),
                OurCompanyName = rdr["OurCompanyName"].ToString(),
                RoleNames = rdr["RoleNames"].ToString(),
                User = new User
                {
                    Id = Int("Subject_UserId"),
                    UserLogin = rdr["UserName"].ToString(),
                    UserSymbol = rdr["UserAbbrev"].ToString(),
                    UserName = rdr["PersonName"].ToString(),
                    UserIsBlocked = Int("IsBlocked") == 1
                }
            };
        }

        #endregion
    }
}
