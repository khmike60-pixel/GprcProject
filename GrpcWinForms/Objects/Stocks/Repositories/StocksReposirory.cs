using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.Location;
using GrpcCommonNet.Library.Stock;
using GrpcWinForms.GrpcUtils;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;
using System.Xml.Linq;

namespace GrpcWinForms.Objects.Stocks.Repositories
{
    public class StocksReposirory
    {
        public static async Task<List<Stock>> GetStocksAsync(string name)
        {
            try
            {
                ListStockRequest request = new ListStockRequest() {Name = name};
                ListStockResponse response = await GrpcRetry.CallAsync(() =>
                    GrpcClients.GrpcClients.Stock.GetListStockAsync(request).ResponseAsync); 
                if (response.Result.Status == Status.Ok) return new List<Stock>(response.Stocks);
                else return new List<Stock>();
            }
            catch (Exception ex) 
            {
                throw new Exception($"Ошибка при получении списка складов: {ex.Message}", ex);
            }
        }

        /// <summary>
        /// Места хранения (global_db.locations, тип 2) для дерева.
        /// rootId > 0 — только это место и вложенные в него; 0 — все места.
        /// Если родитель места не входит в список (город или место вне ветки), ParentId = 0.
        /// </summary>
        public static async Task<List<Location>> GetPlacesAsync(int rootId = 0)
        {
            try
            {
                ListLocationRequest request = new ListLocationRequest() { Type = LocationType.LocationPlace };
                ListLocationResponse response = await GrpcRetry.CallAsync(() =>
                    GrpcClients.GrpcClients.Location.GetListLocationAsync(request).ResponseAsync);
                if (response.Result.Status != Status.Ok)
                    throw new Exception(response.Result.Message);

                List<Location> places = response.Locations
                    .Where(l => l.Type == LocationType.LocationPlace)
                    .Where(l => rootId == 0 || ("," + l.Ids + ",").Contains("," + rootId + ","))
                    .ToList();

                HashSet<int> ids = places.Select(p => p.Id).ToHashSet();
                foreach (Location place in places)
                    if (!ids.Contains(place.ParentId)) place.ParentId = 0;

                return places;
            }
            catch (Exception ex)
            {
                throw new Exception($"Ошибка при получении списка мест хранения: {ex.Message}", ex);
            }
        }
    }
}
