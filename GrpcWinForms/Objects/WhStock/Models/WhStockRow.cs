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

        /// <summary>Наличие на начало периода.</summary>
        public decimal BeginStockQty { get; set; }

        /// <summary>Занято на начало периода. null — у места хранения.</summary>
        public decimal? BeginReservedQty { get; set; }

        /// <summary>Свободно на начало периода. null — у места хранения.</summary>
        public decimal? BeginFreeQty => BeginStockQty - BeginReservedQty;

        /// <summary>Приход за период.</summary>
        public decimal IncomeQty { get; set; }

        /// <summary>Расход за период.</summary>
        public decimal OutcomeQty { get; set; }

        /// <summary>Наличие на конец периода.</summary>
        public decimal StockQty { get; set; }

        /// <summary>Занято на конец периода: действующие брони и непринятые отгрузки на другой склад. null — у места хранения.</summary>
        public decimal? ReservedQty { get; set; }

        /// <summary>Свободно на конец периода: наличие минус занятое. null — у места хранения.</summary>
        public decimal? FreeQty => StockQty - ReservedQty;
    }
}
