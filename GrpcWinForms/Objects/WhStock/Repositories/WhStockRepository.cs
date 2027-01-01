using Google.Protobuf.WellKnownTypes;
using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.Product;
using GrpcCommonNet.Library.WhDocument;
using GrpcCommonNet.Proto.Utils;
using GrpcWinForms.Controls.PermissionManager;
using GrpcWinForms.GrpcUtils;
using GrpcWinForms.Objects.Locations.Repositories;
using GrpcWinForms.Objects.Products.ProductsForm;
using GrpcWinForms.Objects.WhDocuments.Models;
using GrpcWinForms.Objects.WhStock.Models;

namespace GrpcWinForms.Objects.WhStock.Repositories
{
    /// <summary>Данные формы остатков. Ошибка сервера — исключение с его текстом.</summary>
    public static class WhStockRepository
    {
        /// <summary>Объект прав формы «Остатки».</summary>
        public const string RightCode = "WhStock";

        /// <summary>
        /// Остатки на начало и конец периода и обороты за него; дни from и to входят в период.
        /// Операции позже текущего момента сервер не учитывает.
        /// locationId — склад или место с вложенными (0 — все склады);
        /// onlyPresent — только товары с остатком, бронью или движением за период, иначе весь каталог.
        /// byLocation — отдельная строка на каждый склад и место, где лежит товар; бронь и свободное — по складу в целом.
        /// ConfirmedAt — на какой момент остатки подтверждены; null — не подтверждались.
        /// </summary>
        public static async Task<(List<WhStockRow> Rows, DateTime? ConfirmedAt)> ListAsync(DateTime from, DateTime to, int locationId, string name, bool onlyPresent,
            bool byLocation = false)
        {
            var request = new ListWhStockRequest
            {
                LocationId = locationId,
                NameCode = name,
                OnlyPresent = onlyPresent,
                ByLocation = byLocation,
                DateFrom = ToTimestamp(from.Date),
                DateTo = ToTimestamp(to.Date.AddDays(1).AddSeconds(-1))
            };
            ListWhStockResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.WhDocument.ListWhStockAsync(request).ResponseAsync);
            Check(response.Result, "сервер не вернул остатки");

            List<WhStockRow> rows = response.Items.Select(i => new WhStockRow
            {
                Id = i.ProductId,
                Name = i.Name,
                NameOur = string.IsNullOrWhiteSpace(i.NameOur) ? i.Name : i.NameOur,
                ProducerCode = i.ProducerCode,
                UnitName = i.Unit,
                UnitId = i.UnitId,
                ParentId = i.ParentId,
                LocationId = i.LocationId,
                PlaceName = i.LocationName,
                WarehouseId = i.WarehouseId,
                WarehouseName = i.WarehouseName,
                WarehouseStockQty = i.LocationId > 0 ? MyConvert.ToDecimal(i.WarehouseStockQty) : null,
                BeginWarehouseStockQty = i.LocationId > 0 ? MyConvert.ToDecimal(i.BeginWarehouseStockQty) : null,
                BeginStockQty = MyConvert.ToDecimal(i.BeginStockQty),
                BeginReservedQty = response.HasReserved ? MyConvert.ToDecimal(i.BeginReservedQty) : null,
                IncomeQty = MyConvert.ToDecimal(i.IncomeQty),
                OutcomeQty = MyConvert.ToDecimal(i.OutcomeQty),
                StockQty = MyConvert.ToDecimal(i.StockQty),
                ReservedQty = response.HasReserved ? MyConvert.ToDecimal(i.ReservedQty) : null
            }).ToList();
            return (rows, ToLocal(response.ConfirmedAt));
        }

        /// <summary>Операции и брони товара за период с отбором как в ListAsync. Operations — по дате.</summary>
        public static async Task<(List<WhStockOperationRow> Operations, List<WhStockOperationRow> Reserves)> ListOperationsAsync(
            int productId, int locationId, DateTime from, DateTime to)
        {
            var request = new ListWhStockOperationsRequest
            {
                ProductId = productId,
                LocationId = locationId,
                DateFrom = ToTimestamp(from.Date),
                DateTo = ToTimestamp(to.Date.AddDays(1).AddSeconds(-1))
            };
            ListWhStockOperationsResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.WhDocument.ListWhStockOperationsAsync(request).ResponseAsync);
            Check(response.Result, "сервер не вернул операции");

            return (response.Operations.Select(o => ToRow(o, isReserve: false)).ToList(),
                    response.Reserves.Select(o => ToRow(o, isReserve: true)).ToList());
        }

        private static WhStockOperationRow ToRow(WhStockOperation o, bool isReserve)
        {
            decimal qty = MyConvert.ToDecimal(o.Qty);
            return new WhStockOperationRow
            {
                Document = o.Document,
                Number = o.Document?.Number ?? string.Empty,
                Date = ToLocal(o.Date),
                DateEnd = ToLocal(o.DateEnd),
                WarehouseName = o.WarehouseName,
                PlaceName = o.PlaceName,
                ContragentName = o.ContragentName,
                UserBy = o.UserBy,
                IncomeQty = !isReserve && qty > 0 ? qty : 0,
                OutcomeQty = !isReserve && qty < 0 ? -qty : 0,
                BeginQty = isReserve && o.AtBegin ? qty : 0,
                EndQty = isReserve && o.AtEnd ? qty : 0
            };
        }

        /// <summary>
        /// Переносит подтверждённые остатки всех складов на конец дня date, вперёд или назад.
        /// Previous — прежняя дата (null — не подтверждались), Count — записано остатков, Negative — отрицательных.
        /// </summary>
        public static async Task<(DateTime Confirmed, DateTime? Previous, int Count, int Negative)> TransferAsync(DateTime date)
        {
            var request = new TransferWhStockRequest { Date = ToTimestamp(date.Date) };
            TransferWhStockResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.WhDocument.TransferWhStockAsync(request).ResponseAsync);
            Check(response.Result, "остатки не перенесены");
            return (ToLocal(response.ConfirmedAt) ?? date.Date, ToLocal(response.PreviousAt), response.RowCount, response.NegativeCount);
        }

        /// <summary>Каталог товаров — группы и виды (как в форме «Номенклатура»).</summary>
        public static async Task<List<TreeCatalog>> ListCatalogAsync()
        {
            var request = new CatalogFilterRequest { Id = 0, FieldMask = new FieldMask() };
            request.FieldMask.Paths.AddRange(new[] { "id", "name", "parent_id", "parent_ids", "parent_names", "type_line" });
            TreeCatalogResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Product.TreeCatalogAsync(request).ResponseAsync);
            if (response.Result != null) Check(response.Result, "сервер не вернул каталог товаров");   // пустой каталог приходит без Result

            return response.Catalog.Select(c => new TreeCatalog
            {
                Id = c.Id,
                Name = c.Name,
                ParentId = c.ParentId,
                ParentIds = c.ParentIds,
                ParentNames = c.ParentNames,
                IsProductKind = c.TypeLine == 1
            }).ToList();
        }

        /// <summary>
        /// Склады, на которых у пользователя есть просмотр остатков, и их места хранения. Место, у которого родителя в списке нет (город),
        /// становится корнем дерева.
        /// </summary>
        public static async Task<List<TreePlace>> ListPlacesAsync()
        {
            List<Location> warehouses = await LocationsRepository.ListAsync(LocationType.LocationWarehouse);
            List<Location> storages = await LocationsRepository.ListAsync(LocationType.LocationStorage);

            List<Location> places = warehouses.Concat(storages)
                .Where(l => l.Type == LocationType.LocationWarehouse || l.Type == LocationType.LocationStorage)
                .GroupBy(l => l.Id).Select(g => g.First())
                .ToList();
            // Место доступно, если доступен его склад (места бывают вложенными)
            HashSet<int> allowed = await Rights.WarehousesAsync(RightCode, Rights.View);
            Dictionary<int, Location> byId = places.ToDictionary(l => l.Id);
            places = places.Where(l =>
            {
                Location? node = l;
                for (int depth = 0; node != null && node.Type != LocationType.LocationWarehouse && depth < 50; depth++)
                    node = byId.GetValueOrDefault(node.ParentId);
                return node != null && allowed.Contains(node.Id);
            }).ToList();

            HashSet<int> ids = places.Select(l => l.Id).ToHashSet();

            return places.Select(l => new TreePlace
            {
                Id = l.Id,
                ParentId = ids.Contains(l.ParentId) ? l.ParentId : 0,
                Name = l.Name
            }).ToList();
        }

        private static DateTime? ToLocal(Timestamp? value) => value?.ToDateTime().ToLocalTime();

        private static Timestamp ToTimestamp(DateTime local) =>
            Timestamp.FromDateTime(DateTime.SpecifyKind(local, DateTimeKind.Local).ToUniversalTime());

        private static void Check(Result? result, string defaultMessage)
        {
            if (result != null && result.Status == Status.Ok) return;
            throw new InvalidOperationException(string.IsNullOrWhiteSpace(result?.Message) ? defaultMessage : result.Message);
        }
    }
}
