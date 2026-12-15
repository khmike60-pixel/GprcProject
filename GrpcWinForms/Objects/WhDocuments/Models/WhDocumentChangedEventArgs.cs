using GrpcCommonNet.Library.Common;

namespace GrpcWinForms.Objects.WhDocuments.Models
{
    /// <summary>Аргументы события об изменении складского документа.</summary>
    public class WhDocumentChangedEventArgs : EventArgs
    {
        /// <summary>Документ после изменения (для Deleted — удалённый документ, достаточно Id).</summary>
        public WhDocument Document { get; }
        public WhDocumentChangeType ChangeType { get; }

        public WhDocumentChangedEventArgs(WhDocument document, WhDocumentChangeType changeType)
        {
            Document = document;
            ChangeType = changeType;
        }
    }

    public enum WhDocumentChangeType
    {
        Created,
        Updated,
        Deleted
    }
}
