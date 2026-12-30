using Google.Protobuf.WellKnownTypes;
using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.Product;
using GrpcCommonNet.Library.WhDocument;
using GrpcCommonNet.Proto.Utils;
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
        /// <summary>
        /// Остатки на конец дня date; null или сегодня — сейчас.
        /// locationId — склад или место с вложенными (0 — все склады);
        /// onlyPresent — только товары с остатком или бронью, иначе весь каталог.
        /// </summary>
        public static async Task<List<WhStockRow>> ListAsync(DateTime? date, int locationId, string name, bool onlyPresent)
        {
            var request = new ListWhStockRequest { LocationId = locationId, NameCode = name, OnlyPresent = onlyPresent };
            if (date is DateTime day && day.Date < DateTime.Today)
                request.Date = Timestamp.FromDateTime(
                    DateTime.SpecifyKind(day.Date.AddDays(1).AddSeconds(-1), DateTimeKind.Local).ToUniversalTime());
            ListWhStockResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.WhDocument.ListWhStockAsync(request).ResponseAsync);
            Check(response.Result, "сервер не вернул остатки");

            return response.Items.Select(i => new WhStockRow
            {
                Id = i.ProductId,
                Name = i.Name,
                NameOur = string.IsNullOrWhiteSpace(i.NameOur) ? i.Name : i.NameOur,
                ProducerCode = i.ProducerCode,
                UnitName = i.Unit,
                ParentId = i.ParentId,
                StockQty = MyConvert.ToDecimal(i.StockQty),
                ReservedQty = response.HasReserved ? MyConvert.ToDecimal(i.ReservedQty) : null
            }).ToList();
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
        /// Склады и их места хранения для выбора. Место, у которого родителя в списке нет (город),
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
            HashSet<int> ids = places.Select(l => l.Id).ToHashSet();

            return places.Select(l => new TreePlace
            {
                Id = l.Id,
                ParentId = ids.Contains(l.ParentId) ? l.ParentId : 0,
                Name = l.Name
            }).ToList();
        }

        private static void Check(Result? result, string defaultMessage)
        {
            if (result != null && result.Status == Status.Ok) return;
            throw new InvalidOperationException(string.IsNullOrWhiteSpace(result?.Message) ? defaultMessage : result.Message);
        }
    }
}
