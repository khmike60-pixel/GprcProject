namespace GrpcWinForms.Objects.WhStock.Models
{
    /// <summary>
    /// Посредник события «остатки изменились» (по образцу WhDocumentEventService).
    /// Порождают ордера: исполнение и откат, подтверждение и отмена отгрузки на другой склад, снятие брони;
    /// а также перенос остатков.
    /// Подписана форма остатков. Событие действует внутри этой программы: об изменениях
    /// с других рабочих мест не сообщает.
    /// </summary>
    public class WhStockEventService
    {
        public static WhStockEventService Instance { get; } = new WhStockEventService();

        private WhStockEventService() { }

        /// <summary>Изменились наличие или бронь.</summary>
        public event EventHandler<WhStockChangedEventArgs>? WhStockChanged;

        /// <param name="documentId">Документ, который изменил остатки; 0 — перенос остатков.</param>
        public void RaiseWhStockChanged(int documentId) =>
            WhStockChanged?.Invoke(this, new WhStockChangedEventArgs(documentId));
    }

    public class WhStockChangedEventArgs : EventArgs
    {
        public WhStockChangedEventArgs(int documentId) => DocumentId = documentId;

        /// <summary>Документ, который изменил остатки.</summary>
        public int DocumentId { get; }
    }
}
