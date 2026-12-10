using GrpcCommonNet.Library.Common;

namespace GrpcWinForms.Objects.DocumentTypes.Views
{
    /// <summary>Схема переходов типа документа: матрица «из статуса — в статус».</summary>
    public interface IDocumentStatusTransitionsView
    {
        /// <summary>Тип документа, переходы которого показываются.</summary>
        int DocumentTypeId { get; }

        /// <summary>Строит матрицу заново: статусы в порядке сортировки и все переходы типа.</summary>
        void ShowMatrix(IList<DocumentStatus> statuses, IList<DocumentStatusTransition> transitions);

        /// <summary>Заменяет переходы одного статуса (одну строку матрицы).</summary>
        void ReplaceTransitionsFrom(int fromStatusId, IList<DocumentStatusTransition> transitions);

        /// <summary>Замечания по схеме: финальные и недостижимые статусы.</summary>
        void ShowWarnings(string text);

        void ShowMessage(string text, string caption = "");

        event EventHandler? ViewLoaded;
        event EventHandler? RefreshRequested;
        event EventHandler<TransitionsChangedEventArgs>? TransitionsChangeRequested;
    }
}
