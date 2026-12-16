using GrpcCommonNet.Library.Common;

namespace GrpcWinForms.Objects.Products.Models
{
    /// <summary>Строка списка товаров каталога (свойства совпадают с именами колонок грида).</summary>
    public class ProductRow
    {
        public Product Product { get; }
        public string Unit { get; }

        public ProductRow(Product product, string unit)
        {
            Product = product ?? throw new ArgumentNullException(nameof(product));
            Unit = unit ?? string.Empty;
        }

        public ProductRow(Product product)
        {
            Product = product ?? throw new ArgumentNullException(nameof(product));
            Unit = product.Unit?.Rem ?? string.Empty;
        }

        public int Id => Product.Id;
        public string Code => Product.Name;                 // мнемокод (MCode)
        public string Name => string.IsNullOrWhiteSpace(Product.NameOur) ? Product.Name : Product.NameOur;
        public string Article => Product.ProducerCode;      // код производителя
    }
}
