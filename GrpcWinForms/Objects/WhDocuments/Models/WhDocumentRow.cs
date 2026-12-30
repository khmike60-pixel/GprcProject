using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Proto.Utils;

namespace GrpcWinForms.Objects.WhDocuments.Models
{
    /// <summary>
    /// Строка списка складских документов. Свойства совпадают с именами колонок грида.
    /// Сумма документа попадает в «Приход» или «Расход» по ветке его типа.
    /// </summary>
    public class WhDocumentRow
    {
        public WhDocument Document { get; }
        private readonly bool isIncoming;
        private readonly bool isOutgoing;

        public WhDocumentRow(WhDocument document, bool isIncoming, bool isOutgoing)
        {
            Document = document ?? throw new ArgumentNullException(nameof(document));
            this.isIncoming = isIncoming;
            this.isOutgoing = isOutgoing;
        }

        public int Id => Document.Id;
        /// <summary>Краткое наименование статуса; пустое — колонка пуста (полное наименование не подставляется).</summary>
        public string Status => Document.Status?.Short?.Trim() ?? string.Empty;
        /// <summary>Полное наименование статуса — подсказка к колонке «Статус».</summary>
        public string StatusName => Document.Status?.Name?.Trim() ?? string.Empty;
        /// <summary>Дата текущего статуса (у черновика — дата документа).</summary>
        public DateTime? StatusDate => Document.StatusDate?.ToDateTime().ToLocalTime();
        public string Number => Document.Number;
        public DateTime? Date => Document.Date?.ToDateTime().ToLocalTime();
        /// <summary>Тип строки: у строки ордера — ордер-представление, иначе тип документа.</summary>
        public string Type => (Document.View ?? Document.Type)?.Name ?? string.Empty;
        public string ContragentFrom => Document.ContragentFrom?.Name ?? string.Empty;
        public string LocationFrom => Document.LocationFrom?.Name ?? string.Empty;
        public string ContragentTo => Document.ContragentTo?.Name ?? string.Empty;
        public string LocationTo => Document.LocationTo?.Name ?? string.Empty;
        public decimal? Income => isIncoming ? Total : null;
        public decimal? Outcome => isOutgoing ? Total : null;
        public string Comment => Document.Comment;

        private decimal? Total => Document.Sum == null ? null : MyConvert.ToDecimal(Document.Sum);
    }
}
