using GrpcCommonNet.Library.Common;

namespace GrpcWinForms.Objects.WhDocuments.Models
{
    /// <summary>
    /// Посредник событий складских документов (как ContractEventService у контрактов).
    /// Форма документа сообщает о сохранении, формы списков подписываются и переизображают строку.
    /// </summary>
    public class WhDocumentEventService
    {
        public static WhDocumentEventService Instance { get; } = new WhDocumentEventService();

        private WhDocumentEventService() { }

        /// <summary>Документ создан, изменён или удалён.</summary>
        public event EventHandler<WhDocumentChangedEventArgs>? WhDocumentChanged;

        public void RaiseWhDocumentChanged(WhDocument document, WhDocumentChangeType changeType)
        {
            WhDocumentChanged?.Invoke(this, new WhDocumentChangedEventArgs(document, changeType));
        }
    }
}
