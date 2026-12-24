using Google.Protobuf.WellKnownTypes;
using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.Stock;
using MySql.Data.MySqlClient;
using MySqlX.XDevAPI.Common;
using System.Data.Common;

public class StockRepository
{
    private readonly string _connectionString = "";
    private readonly ILogger<StockRepository> _logger;

    public StockRepository(ILogger<StockRepository> logger, IConfiguration configuration)
    {
        _logger = logger;
        _connectionString = configuration.GetConnectionString("MySql");
    }

    public async Task<List<Stock>> GetListStocksAsync(ListStockRequest request)
    {
        try
        {
            List<Stock> stocks = new();
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();
            using var cmd = conn.CreateCommand();
            cmd.CommandText = $@"
            select 
                s.*,
                p.location_name AS Place_Name, p.location_ids AS Place_Ids, p.location_names AS Place_Names,
                g.location_id AS City_Id, g.location_name AS City_Name
            from cwatis.stocks s
                left join global_db.locations p on p.location_id = s.place_id
                left join global_db.locations g on g.location_id = (
                    select a.location_id
                      from global_db.locations a
                     where a.location_type < 2
                       and FIND_IN_SET(a.location_id, p.location_ids) > 0
                     order by CHAR_LENGTH(a.location_ids) desc
                     limit 1)
            where 1 = 1
                and (ifnull(@_name,'') = '' or s.stock_name like CONCAT('%',@_name,'%'))
            ";
            cmd.Parameters.AddWithValue("@_name", request.Name);
            using var rdr = await cmd.ExecuteReaderAsync();
            while (await rdr.ReadAsync())
                stocks.Add(FillStock(rdr));

            List<Stock> resultStocks = new();
            if (request.FieldMask != null && request.FieldMask.Paths.Count != 0)
            {
                foreach(Stock stock  in stocks)
                {
                    Stock item = new Stock();
                    request.FieldMask.Merge(stock, item);
                    resultStocks.Add(item);
                }
            }
            else {  resultStocks = stocks; }

            return resultStocks;
        }
        catch (Exception ex)
        {
            throw new Exception("Ошибка в GetListStocksAsync: " + ex.Message);
        }
    }

    

    private Stock FillStock(DbDataReader rdr)
    {
        Stock stock = new();
        stock.Id = rdr["stock_Id"] == DBNull.Value? 0: Convert.ToInt32(rdr["stock_Id"]);
        stock.Name = rdr["stock_name"].ToString();
        stock.Place = new Location()
        {
            Id = rdr["place_Id"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["place_Id"]),
            Name = rdr["Place_Name"] == DBNull.Value ? string.Empty : rdr["Place_Name"].ToString(),
            Ids = rdr["Place_Ids"] == DBNull.Value ? string.Empty : rdr["Place_Ids"].ToString(),
            Names = rdr["Place_Names"] == DBNull.Value ? string.Empty : rdr["Place_Names"].ToString(),
            Type = LocationType.LocationWarehouse
        };
        stock.City = new Location()
        {
            Id = rdr["City_Id"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["City_Id"]),
            Name = rdr["City_Name"] == DBNull.Value ? string.Empty : rdr["City_Name"].ToString()
        };
        return stock;
    }
}
