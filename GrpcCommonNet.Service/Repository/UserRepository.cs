using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.Unit;
using GrpcCommonNet.Library.User;
using GrpcCommonNet.Service.Models;
using MySql.Data.MySqlClient;
using System;
using System.Data.Common;
using System.Drawing.Text;

namespace GrpcCommonNet.Service.Repository
{
    public class UserRepository
    {
        private readonly string _connectionString = "";
        private readonly ILogger<UserRepository> _logger;

        public UserRepository(ILogger<UserRepository> logger, IConfiguration configuration)
        {
            _logger = logger;
            _connectionString = configuration.GetConnectionString("MySql");
        }

        #region Методы работы с пользователем
        /// <summary>Пользователь по Id; null — не найден.</summary>
        public async Task<User?> GetUserByIdAsync(int userId, UserData userData)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                return await ReadUserAsync(conn, userId);
            }
            catch (Exception ex)
            {
                throw new Exception("Ошибка в GetUserByIdAsync: " + ex.Message, ex);
            }
        }

        public async Task<List<User>> GetListAsync(UserFilterRequest request, UserData userData)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                string query = $@"
                    SELECT distinct  u.UserId UserId, u.UserAbbrev UserSymbol, u.UserName UserLogin, u.IsBlockUser UserIsBlocked,
                        ifnull(vc.type,2) type, vc.ContragentId, vc.Short, vc.Name
                    FROM refers.m_user u 
                        left JOIN global_db.v_contragents vc ON vc.ContragentId = u.ID_M_SUBJ 
                        left join refers.m_user_system us on us.UserId = u.UserId      
                        left join refers.m_system s on us.MSysId = s.MSysId      
                    WHERE 1 = 1
                        and (ifnull(@login,'') = '' or u.UserName Like CONCAT('%',@login,'%') or vc.Short Like CONCAT('%',@login,'%'))
                        and (ifnull(@ApplicationName,'') = '' or s.MSysName Like CONCAT('%',@ApplicationName,'%') or s.BaseName Like CONCAT('%',@ApplicationName,'%') or s.ProductName Like CONCAT('%',@ApplicationName,'%'))
                        and (ifnull(@isBlocked,'') = '' OR u.IsBlockUser = @isBlocked);
                    ";
                using var cmd = new MySqlCommand(query, conn);
                cmd.Parameters.AddWithValue("@login", request.UserLogin ?? string.Empty);
                cmd.Parameters.AddWithValue("@ApplicationName", request.ApplicationName ?? string.Empty);
                cmd.Parameters.AddWithValue("@isBlocked", request.HasUserIsBlocked ? request.UserIsBlocked : string.Empty);
                using var rdr = await cmd.ExecuteReaderAsync();
                List<User> users = new List<User>();
                while (await rdr.ReadAsync())
                {
                    User user = UserFill(rdr);
                    users.Add(user);
                }
                return users;
            }
            catch (Exception ex)
            {
                throw new Exception("Ошибка в GetListAsync: " + ex);
            }
            ;
        }

        /// <summary>Создание пользователя. Пароль приходит открытым текстом, в БД пишется хеш.</summary>
        public async Task<User> CreateUserAsync(User user, UserData userData)
        {
            if (user.Id > 0) throw new ArgumentException("Неправильные данные пользователя");
            if (string.IsNullOrWhiteSpace(user.UserLogin)) throw new ArgumentException("Укажите логин");
            if (string.IsNullOrWhiteSpace(user.UserPassword)) throw new ArgumentException("Укажите пароль");

            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();

                string login = user.UserLogin.Trim();
                int contragentId = user.Contragent?.Id ?? 0;

                using var cmd = new MySqlCommand(@"
                    INSERT INTO refers.m_user (UserAbbrev, ID_M_SUBJ, UserName, PW, IsBlockUser, UserAccess)
                    VALUES (@Symbol, @ContragentId, @Login, @Password, @IsBlocked, @Access);", conn);
                cmd.Parameters.AddWithValue("@Symbol", user.UserSymbol);
                cmd.Parameters.AddWithValue("@ContragentId", contragentId > 0 ? contragentId : DBNull.Value);
                cmd.Parameters.AddWithValue("@Login", login);
                cmd.Parameters.AddWithValue("@Password", Crypt.GetPasswordHash(user.UserPassword, login));
                cmd.Parameters.AddWithValue("@IsBlocked", user.UserIsBlocked);
                cmd.Parameters.AddWithValue("@Access", user.UserAccess);
                await cmd.ExecuteNonQueryAsync();

                return await ReadUserAsync(conn, (int)cmd.LastInsertedId)
                    ?? throw new InvalidOperationException("Созданный пользователь не найден");
            }
            catch (Exception ex)
            {
                throw new Exception("Ошибка в CreateUserAsync: " + ex.Message, ex);
            }
        }

        /// <summary>
        /// Изменение пользователя: меняются только переданные поля (optional в UpdateUserRequest).
        /// Пустой пароль — пароль не меняется. Хеш пароля зависит от логина, поэтому при смене
        /// логина нужен новый пароль. null — пользователь не найден.
        /// </summary>
        public async Task<User?> UpdateUserAsync(UpdateUserRequest request, UserData userData)
        {
            if (request.Id <= 0) throw new ArgumentException("Не указан пользователь");

            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();

            User? current = await ReadUserAsync(conn, request.Id);
            if (current == null) return null;

            string login = current.UserLogin.Trim();
            bool hasPassword = !string.IsNullOrWhiteSpace(request.UserPassword);

            var sets = new List<string>();
            using var cmd = conn.CreateCommand();

            if (request.HasUserLogin)
            {
                string newLogin = request.UserLogin.Trim();
                if (newLogin == "") throw new ArgumentException("Укажите логин");
                if (newLogin.ToUpper() != login.ToUpper() && !hasPassword)
                    throw new ArgumentException("При смене логина укажите пароль: без него пользователь не сможет войти");
                login = newLogin;
                sets.Add("UserName = @Login");
                cmd.Parameters.AddWithValue("@Login", login);
            }
            if (hasPassword)
            {
                sets.Add("PW = @Password");
                cmd.Parameters.AddWithValue("@Password", Crypt.GetPasswordHash(request.UserPassword, login));
            }
            if (request.HasUserSymbol)
            {
                sets.Add("UserAbbrev = @Symbol");
                cmd.Parameters.AddWithValue("@Symbol", request.UserSymbol);
            }
            if (request.ContragentId > 0)
            {
                sets.Add("ID_M_SUBJ = @ContragentId");
                cmd.Parameters.AddWithValue("@ContragentId", request.ContragentId);
            }
            if (request.HasUserIsBlocked)
            {
                sets.Add("IsBlockUser = @IsBlocked");
                cmd.Parameters.AddWithValue("@IsBlocked", request.UserIsBlocked);
            }
            if (request.HasUserAccess)
            {
                sets.Add("UserAccess = @Access");
                cmd.Parameters.AddWithValue("@Access", request.UserAccess);
            }

            if (sets.Count > 0)
            {
                cmd.CommandText = "UPDATE refers.m_user SET " + string.Join(", ", sets) + " WHERE UserId = @Id;";
                cmd.Parameters.AddWithValue("@Id", request.Id);
                await cmd.ExecuteNonQueryAsync();
            }

            return await ReadUserAsync(conn, request.Id);
        }

        public async Task<bool> DeleteUserAsync(long userId,UserData userData)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                string query = $@"DELETE FROM refers.m_user 
                                WHERE UserId = @Id;";

                using var cmd = new MySqlCommand(query, conn);
                cmd.Parameters.AddWithValue("@Id", userId);
                int qty = await cmd.ExecuteNonQueryAsync();
                if (qty == 0) return false;
                else return true;
            }
            catch (Exception ex)
            {
                throw new Exception("Ошибка в UpdateUser:\n", ex);
            }
        }

        public async Task<List<int>> DeleteIdsUserAsync(List<int> ids, UserData userData)
        {
            try {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                string string_ids = string.Join(",", ids);
                string query = $@"DELETE IGNORE FROM refers.m_user 
                              WHERE UserId in ({string_ids});
                              SELECT u.UserId FROM refers.m_user u
                              WHERE u.UserId IN ({string_ids});                   
                              ";

                using var cmd = new MySqlCommand(query, conn);
                using var rdr = await cmd.ExecuteReaderAsync();

                List<int> undeleted = new List<int>();

                while (rdr.Read()) 
                    undeleted.Add(rdr.GetInt32(0));
                return undeleted;
            }
            catch (Exception ex) {
                throw new Exception("Ошибка в DeleteIdsUserAsync:\n", ex);
            }

        }

        #endregion

        #region Внутренние  методы
        private async Task<User?> ReadUserAsync(MySqlConnection conn, int userId)
        {
            using var cmd = new MySqlCommand(@"
                SELECT u.UserId UserId, u.UserAbbrev UserSymbol, u.UserName UserLogin, u.IsBlockUser UserIsBlocked,
                       ifnull(vc.type,2) type, vc.ContragentId, vc.Short, vc.Name
                  FROM refers.m_user u
                  LEFT JOIN global_db.v_contragents vc ON vc.ContragentId = u.ID_M_SUBJ
                 WHERE u.UserId = @UserId", conn);
            cmd.Parameters.AddWithValue("@UserId", userId);
            using var rdr = await cmd.ExecuteReaderAsync();
            return await rdr.ReadAsync() ? UserFill(rdr) : null;
        }

        private User UserFill(DbDataReader rdr)
        {
            User user = new User();
            user.Id = rdr["UserId"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["UserId"]);
            user.UserSymbol = rdr["UserSymbol"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["UserSymbol"]);
            user.UserLogin = rdr["UserLogin"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["UserLogin"]);
            user.UserIsBlocked = rdr["UserIsBlocked"] == DBNull.Value ? false : Convert.ToBoolean(rdr["UserIsBlocked"]);
            user.UserName = rdr["Short"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["Short"]);
            user.Contragent = new Contragent()
            {
                Id = rdr["ContragentId"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["ContragentId"]),
                Name = rdr["Name"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["Name"])
            };
            return user;
        }

        #endregion
    }
}
