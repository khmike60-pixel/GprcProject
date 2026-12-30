namespace GrpcWinForms.Objects.WhStock.Models
{
    /// <summary>Строка формы остатков: товар и его количества. Имена свойств — имена колонок грида.</summary>
    public class WhStockRow
    {
        public int Id { get; set; }
        public string Name { get; set; } = string.Empty;
        public string NameOur { get; set; } = string.Empty;
        public string ProducerCode { get; set; } = string.Empty;
        public string UnitName { get; set; } = string.Empty;

        /// <summary>Узел каталога — прямой родитель товара.</summary>
        public int ParentId { get; set; }

        /// <summary>Наличие.</summary>
        public decimal StockQty { get; set; }

        /// <summary>Занято: действующие брони и непринятые отгрузки на другой склад. null — у места хранения.</summary>
        public decimal? ReservedQty { get; set; }

        /// <summary>Свободно: наличие минус занятое. null — у места хранения.</summary>
        public decimal? FreeQty => StockQty - ReservedQty;
    }
}
