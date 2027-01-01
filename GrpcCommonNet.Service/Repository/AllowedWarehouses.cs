using GrpcCommonNet.Service.Models;
using MySql.Data.MySqlClient;
using System.Data;

namespace GrpcCommonNet.Service.Repository
{
    /// <summary>Склады, на которых у пользователя есть право на объект (GetAllowedWarehouses).</summary>
    public static class AllowedWarehouses
    {
        /// <param name="code">Объект прав: WhStock, Doc.Request_Input.</param>
        /// <param name="value">Наименьшее право: 10 — просмотр, 30 — редактирование.</param>
        public static async Task<List<int>> ReadAsync(MySqlConnection conn, UserData user, string code, int value)
        {
            var ids = new List<int>();
            using var cmd = new MySqlCommand("hubtrade.GetAllowedWarehouses", conn) { CommandType = CommandType.StoredProcedure };
            cmd.Parameters.AddWithValue("_UserId", int.TryParse(user.UserId, out int id) ? id : 0);
            cmd.Parameters.AddWithValue("_Code", code);
            cmd.Parameters.AddWithValue("_Value", value);
            using var rdr = await cmd.ExecuteReaderAsync();
            while (await rdr.ReadAsync()) ids.Add(Convert.ToInt32(rdr["Location_Id"]));
            return ids;
        }
    }
}
