using GrpcCommonNet.Library.Common;
using MySql.Data.MySqlClient;
using System.Data;

namespace GrpcCommonNet.Service.Repository
{
    /// <summary>
    /// Вызов процедуры удаления по списку Id.
    /// Процедура принимает p_ids (Id через запятую), удаляет одним DELETE IGNORE
    /// и возвращает набор с Id неудалённых записей; вторая колонка, если есть, — причина.
    /// </summary>
    internal static class DeleteIdsProcedure
    {
        public static async Task<List<UndeletedItem>> ExecuteAsync(
            MySqlConnection conn, string procedure, IEnumerable<int> ids, MySqlTransaction? transaction = null)
        {
            var list = ids.Where(id => id > 0).Distinct().ToList();
            if (list.Count == 0)
                return new List<UndeletedItem>();

            using var cmd = new MySqlCommand(procedure, conn, transaction);
            cmd.CommandType = CommandType.StoredProcedure;
            cmd.Parameters.AddWithValue("p_ids", string.Join(",", list));

            var undeleted = new List<UndeletedItem>();
            using var rdr = await cmd.ExecuteReaderAsync();
            while (await rdr.ReadAsync())
                undeleted.Add(new UndeletedItem
                {
                    Id = rdr.GetInt32(0),
                    Reason = rdr.FieldCount > 1 && !rdr.IsDBNull(1) ? rdr.GetString(1) : ""
                });
            return undeleted;
        }
    }
}
