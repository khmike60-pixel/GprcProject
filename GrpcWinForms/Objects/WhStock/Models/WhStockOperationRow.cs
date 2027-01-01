using GrpcCommonNet.Library.Common;

namespace GrpcWinForms.Objects.WhStock.Models
{
    /// <summary>
    /// Строка панели «Операции» формы остатков: операция, бронь или итог (Document = null).
    /// Имена свойств — имена колонок гридов.
    /// </summary>
    public class WhStockOperationRow
    {
        /// <summary>Документ для открытия: Id, номер, тип с формой. null — строка итога.</summary>
        public WhDocument? Document { get; set; }

        /// <summary>Дата операции; у брони — начало.</summary>
        public DateTime? Date { get; set; }

        /// <summary>Окончание брони (с этого момента товар свободен); null — ещё действует.</summary>
        public DateTime? DateEnd { get; set; }

        public string Number { get; set; } = string.Empty;
        public string TypeName => Document?.Type?.Name ?? string.Empty;
        public string StatusName => Document?.Status?.Name ?? string.Empty;
        public string WarehouseName { get; set; } = string.Empty;
        public string PlaceName { get; set; } = string.Empty;
        public string ContragentName { get; set; } = string.Empty;
        public string UserBy { get; set; } = string.Empty;

        public decimal IncomeQty { get; set; }
        public decimal OutcomeQty { get; set; }

        /// <summary>Остаток после операции.</summary>
        public decimal BalanceQty { get; set; }

        /// <summary>Занято этим документом на начало и на конец периода.</summary>
        public decimal BeginQty { get; set; }
        public decimal EndQty { get; set; }
    }
}
