using Google.Protobuf.WellKnownTypes;
using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.Product;
using GrpcCommonNet.Library.Unit;
using GrpcWinForms.GrpcUtils;

namespace GrpcWinForms.Objects.Products.Repositories
{
    /// <summary>
    /// Товары каталога для формы товара: чтение, создание, изменение и справочники
    /// (единицы измерения, производители, торговые марки). Ошибка сервера — исключение с его текстом.
    /// </summary>
    public static class ProductsRepository
    {
        /// <summary>Поля формы товара — маска изменения (имена как в proto Product).</summary>
        public static readonly string[] FormFields =
            { "name", "name_our", "type", "unit_id", "vendor", "trademark_id", "producer_code", "our_code" };

        /// <summary>Товар по Id (с производителем и торговой маркой).</summary>
        public static async Task<Product> GetAsync(int id)
        {
            ProductResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Product.GetProductAsync(new ProductRequest { Id = id }).ResponseAsync);
            Check(response.Result, "товар не найден");
            return response.Product;
        }

        /// <summary>Создание товара в виде каталога (ParentId); возвращает созданный товар.</summary>
        public static async Task<Product> CreateAsync(Product product)
        {
            CreateProductResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Product.CreateProductAsync(new CreateProductRequest { Product = product }).ResponseAsync);
            Check(response.Result, "товар не создан");
            return response.Product;
        }

        /// <summary>Изменение товара по маске полей; возвращает товар из БД.</summary>
        public static async Task<Product> UpdateAsync(Product product, IEnumerable<string> fields)
        {
            var request = new UpdateProductRequest { Product = product, FieldMask = new FieldMask() };
            request.FieldMask.Paths.AddRange(fields);
            UpdateProductResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Product.UpdateProductAsync(request).ResponseAsync);
            Check(response.Result, "товар не изменён");
            return response.Product;
        }

        /// <summary>Единицы измерения (неархивные).</summary>
        public static async Task<List<Unit>> ListUnitsAsync()
        {
            var request = new ListUnitRequest { IsArchive = false };
            ListUnitResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Unit.GetListUnitAsync(request).ResponseAsync);
            Check(response.Result, "сервер не вернул единицы измерения");
            return response.Units.ToList();
        }

        /// <summary>Производители: уже указанные у товаров каталога и владельцы торговых марок.</summary>
        public static async Task<List<Contragent>> ListProducersAsync()
        {
            ListProducersResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Product.ListProducersAsync(new ProducerFilterRequest()).ResponseAsync);
            Check(response.Result, "сервер не вернул производителей");
            return response.Producers.ToList();
        }

        /// <summary>Торговые марки; producerId > 0 — только марки этого производителя.</summary>
        public static async Task<List<Trademark>> ListTrademarksAsync(int producerId = 0)
        {
            ListTrademarksResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Product.ListTrademarksAsync(new TrademarkFilterRequest { ProducerId = producerId }).ResponseAsync);
            Check(response.Result, "сервер не вернул торговые марки");
            return response.Trademarks.ToList();
        }

        private static void Check(Result? result, string defaultMessage)
        {
            if (result != null && result.Status == Status.Ok) return;
            string message = result?.Message ?? string.Empty;
            // Сервер добавляет «Ошибка в XxxAsync: » — пользователю нужен только текст ошибки
            message = System.Text.RegularExpressions.Regex.Replace(message, @"^(Ошибка в \w+:\s*)+", string.Empty);
            throw new InvalidOperationException(string.IsNullOrWhiteSpace(message) ? defaultMessage : message);
        }
    }
}
