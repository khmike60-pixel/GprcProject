using Google.Protobuf;
using Google.Protobuf.WellKnownTypes;
using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.Location;
using GrpcCommonNet.Service.Models;
using MySql.Data.MySqlClient;
using System.Data;
using System.Data.Common;

namespace GrpcCommonNet.Service.Repository
{
    /// <summary>
    /// Места расположения: страны, регионы и города, склады и места хранения (global_db.locations).
    /// Тип: 0 — страна, 1 — регион/город/район, 2 — склад, 3 — место хранения (комната, стеллаж, полка).
    /// Чтение — SQL здесь; запись — процедуры Sql/Locations (Location_Insert, Location_Update, Location_Delete).
    /// </summary>
    public class LocationRepository
    {
        private readonly string _connectionString;
        private readonly ILogger<LocationRepository> _logger;

        public LocationRepository(ILogger<LocationRepository> logger, IConfiguration configuration)
        {
            _logger = logger;
            _connectionString = configuration.GetConnectionString("MySql") ?? "";
        }

        #region Методы работы с Location (страны, города, регионы, ..., склады, ..., полки)

        public async Task<Location> GetLocationAsync(LocationRequest request, UserData userData)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                using var cmd = conn.CreateCommand();
                cmd.CommandText = "SELECT * FROM global_db.locations l WHERE l.location_id = @Id";
                cmd.Parameters.AddWithValue("@Id", request.Id);
                using var rdr = await cmd.ExecuteReaderAsync();

                if (!await rdr.ReadAsync())
                    throw new InvalidOperationException("Место расположения не найдено");

                return ApplyMask(FillLocation(rdr), request.FieldMask);
            }
            catch (Exception ex)
            {
                throw new Exception("Ошибка в GetLocationAsync: " + ex.Message);
            }
        }

        /// <summary>
        /// Список для дерева: места нужного типа, чьё название содержит строку,
        /// и все их предки (чтобы дерево строилось от корня).
        /// Тип: страна — страны; город — города; склад — склады; место хранения — места хранения.
        /// Узел location (id > 0) — только он и вложенные в него (предки выше узла не входят).
        /// </summary>
        public async Task<List<Location>> ListLocationAsync(ListLocationRequest request, UserData userData)
        {
            try
            {
                var locations = new List<Location>();

                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                using var cmd = conn.CreateCommand();
                cmd.CommandText = @"
                    WITH RECURSIVE matched AS (
                        SELECT l.location_id, l.location_ParentId
                          FROM global_db.locations l
                         WHERE l.location_type = @type
                           AND (IFNULL(@string, '') = '' OR l.location_name LIKE CONCAT('%', @string, '%'))
                           AND (@node = 0 OR FIND_IN_SET(@node, l.location_ids) > 0)
                    ),
                    ancestors AS (
                        SELECT m.location_id AS id, m.location_ParentId AS pid
                          FROM matched m
                        UNION
                        SELECT l.location_id, l.location_ParentId
                          FROM global_db.locations l
                          JOIN ancestors a ON l.location_id = a.pid
                    )
                    SELECT l.*
                      FROM global_db.locations l
                      JOIN (SELECT DISTINCT id FROM ancestors) r ON r.id = l.location_id
                     WHERE @node = 0 OR FIND_IN_SET(@node, l.location_ids) > 0
                     ORDER BY l.location_names";

                int type = request.Type switch
                {
                    LocationType.LocationCity => 1,
                    LocationType.LocationWarehouse => 2,
                    LocationType.LocationStorage => 3,
                    _ => 0
                };
                cmd.Parameters.AddWithValue("@string", request.Name ?? "");
                cmd.Parameters.AddWithValue("@type", type);
                cmd.Parameters.AddWithValue("@node", request.Location?.Id ?? 0);

                using var rdr = await cmd.ExecuteReaderAsync();
                while (await rdr.ReadAsync())
                    locations.Add(ApplyMask(FillLocation(rdr), request.FieldMask));

                return locations;
            }
            catch (Exception ex)
            {
                throw new Exception("Ошибка в ListLocationAsync: " + ex.Message);
            }
        }

        /// <summary>Изменение через global_db.Location_Update: родитель (0 — не менять), название, данные,
        /// краткое обозначение склада или места хранения (пусто — не менять).</summary>
        public async Task<Location> UpdateLocationAsync(UpdateLocationRequest request, UserData userData)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();

                using var command = new MySqlCommand("global_db.Location_Update", conn);
                command.CommandType = CommandType.StoredProcedure;
                command.Parameters.AddWithValue("p_id", request.Location.Id);
                command.Parameters.AddWithValue("p_target_parentId", request.Location.ParentId);
                command.Parameters.AddWithValue("p_new_name", request.Location.Name ?? "");
                command.Parameters.AddWithValue("p_data", DataToJson(request.Location.Data));
                command.Parameters.AddWithValue("p_new_code", request.Location.Code ?? "");

                using var rdr = await command.ExecuteReaderAsync();
                if (!await rdr.ReadAsync())
                    throw new InvalidOperationException("Место расположения не найдено");

                return ApplyMask(FillLocation(rdr), request.FieldMask);
            }
            catch (Exception ex)
            {
                throw new Exception("Ошибка в UpdateLocationAsync: " + ex.Message);
            }
        }

        /// <summary>
        /// Удаление по списку одним вызовом global_db.Location_Delete.
        /// Не удаляются места с потомками вне списка и места, на которые есть ссылки.
        /// </summary>
        /// <returns>Не удалённые id.</returns>
        public async Task<List<int>> DeleteLocationAsync(DeleteLocationRequest request, UserData userData)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                var undeleted = await DeleteIdsProcedure.ExecuteAsync(conn, "global_db.Location_Delete", request.Ids);
                return undeleted.Select(u => u.Id).ToList();
            }
            catch (Exception ex)
            {
                throw new Exception("Ошибка в DeleteLocationAsync: " + ex.Message);
            }
        }

        /// <summary>
        /// Объединение складов или мест хранения через global_db.Location_Merge (необратимо):
        /// вложенные места и все ссылки переходят к основной записи, объединяемые удаляются.
        /// </summary>
        /// <returns>Основная запись после объединения.</returns>
        public async Task<Location> MergeLocationsAsync(MergeLocationsRequest request, UserData userData)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();

                using var command = new MySqlCommand("global_db.Location_Merge", conn);
                command.CommandType = CommandType.StoredProcedure;
                command.Parameters.AddWithValue("p_main_id", request.MainId);
                command.Parameters.AddWithValue("p_ids", string.Join(",", request.Ids));

                using var rdr = await command.ExecuteReaderAsync();
                if (!await rdr.ReadAsync())
                    throw new InvalidOperationException("Основная запись не найдена");

                return FillLocation(rdr);
            }
            catch (Exception ex)
            {
                throw new Exception("Ошибка в MergeLocationsAsync: " + ex.Message);
            }
        }

        /// <summary>Создание через global_db.Location_Insert. Тип проверяется по родителю;
        /// у склада и места хранения обязательно краткое обозначение.</summary>
        public async Task<Location> CreateLocationAsync(CreateLocationRequest request, UserData userData)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();

                using var command = new MySqlCommand("global_db.Location_Insert", conn);
                command.CommandType = CommandType.StoredProcedure;
                command.Parameters.AddWithValue("p_parent_id", request.Location.ParentId);
                command.Parameters.AddWithValue("p_name", request.Location.Name ?? "");
                command.Parameters.AddWithValue("p_type", (int)request.Location.Type);
                command.Parameters.AddWithValue("p_data", DataToJson(request.Location.Data));
                command.Parameters.AddWithValue("p_code", request.Location.Code ?? "");

                using var rdr = await command.ExecuteReaderAsync();
                if (!await rdr.ReadAsync())
                    throw new InvalidOperationException("Место расположения не создано");

                return FillLocation(rdr);
            }
            catch (Exception ex)
            {
                throw new Exception("Ошибка в CreateLocationAsync: " + ex.Message);
            }
        }

        #endregion

        #region Метод маппинга

        public Location FillLocation(DbDataReader rdr)
        {
            var location = new Location
            {
                Id = Convert.ToInt32(rdr["location_id"]),
                ParentId = rdr["location_ParentId"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["location_ParentId"]),
                Ids = rdr["location_ids"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["location_ids"]) ?? "",
                Names = rdr["location_names"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["location_names"]) ?? "",
                Name = rdr["location_name"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["location_name"]) ?? "",
                Code = rdr["location_code"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["location_code"]) ?? "",
                Codes = rdr["location_codes"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["location_codes"]) ?? ""
            };
            location.Parent = new Location { Id = location.ParentId };

            int type = rdr["location_type"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["location_type"]);
            location.Type = type switch
            {
                1 => LocationType.LocationCity,
                2 => LocationType.LocationWarehouse,
                3 => LocationType.LocationStorage,
                _ => LocationType.LocationCountry
            };

            string json = rdr["location_data"] == DBNull.Value ? "{}" : rdr["location_data"].ToString() ?? "{}";
            location.Data = JsonParser.Default.Parse<Struct>(string.IsNullOrWhiteSpace(json) ? "{}" : json);
            if (location.Data.Fields.TryGetValue("Code2", out var code2) && code2.KindCase == Value.KindOneofCase.StringValue)
                location.Code2 = code2.StringValue;

            return location;
        }

        private static Location ApplyMask(Location source, FieldMask? mask)
        {
            if (mask == null || mask.Paths.Count == 0)
                return source;
            var result = new Location();
            mask.Merge(source, result);
            return result;
        }

        // Struct -> JSON для процедур; пусто — данные не меняются (Update) / {} (Insert)
        private static object DataToJson(Struct? data) =>
            data == null || data.Fields.Count == 0 ? DBNull.Value : JsonFormatter.Default.Format(data);

        #endregion
    }
}
