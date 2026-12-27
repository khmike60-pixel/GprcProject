using GrpcCommonNet.Library.Common;
using GrpcWinForms.Objects.DocumentTypes.Repositories;
using GrpcWinForms.Objects.DocumentTypes.Views;

namespace GrpcWinForms.Objects.DocumentTypes.Presenters
{
    /// <summary>
    /// Схема переходов из формы типа или представления (view.DocumentTypeId). Каждое изменение
    /// сохраняется сразу; системные переходы остаются системными.
    /// </summary>
    public class DocumentStatusTransitionsPresenter
    {
        private readonly IDocumentStatusTransitionsView view;
        private readonly IDocumentStatusesRepository repository;

        private List<DocumentStatus> statuses = new();
        private List<DocumentStatusTransition> transitions = new();

        public DocumentStatusTransitionsPresenter(IDocumentStatusTransitionsView view)
            : this(view, new DocumentStatusesRepository())
        {
        }

        public DocumentStatusTransitionsPresenter(IDocumentStatusTransitionsView view, IDocumentStatusesRepository repository)
        {
            this.view = view ?? throw new ArgumentNullException(nameof(view));
            this.repository = repository ?? throw new ArgumentNullException(nameof(repository));

            this.view.ViewLoaded += (s, e) => SafeAsync.Run(this.view, RefreshAsync);
            this.view.RefreshRequested += (s, e) => SafeAsync.Run(this.view, RefreshAsync);
            this.view.TransitionsChangeRequested += (s, e) => SafeAsync.Run(this.view, () => ChangeAsync(e));
        }

        public async Task RefreshAsync()
        {
            try
            {
                statuses = await repository.GetByTypeAsync(view.DocumentTypeId);
                transitions = await repository.GetTransitionsAsync(view.DocumentTypeId);
                view.ShowMatrix(statuses, transitions);
                view.ShowWarnings(StatusTransitionRules.Describe(statuses, transitions));
            }
            catch (Exception ex)
            {
                view.ShowMessage("Ошибка при получении данных: " + ex.Message, "Ошибка");
            }
        }

        private async Task ChangeAsync(TransitionsChangedEventArgs e)
        {
            try
            {
                List<DocumentStatusTransition> saved = await repository.SetTransitionsAsync(
                    view.DocumentTypeId, e.FromStatusId, e.ToStatusIds, e.SystemIdsToSave(transitions));
                transitions.RemoveAll(t => t.FromStatusId == e.FromStatusId);
                transitions.AddRange(saved);
                view.ReplaceTransitionsFrom(e.FromStatusId, saved);
                view.ShowWarnings(StatusTransitionRules.Describe(statuses, transitions));
            }
            catch (Exception ex)
            {
                // Матрица могла разойтись с сервером — перечитываем
                view.ShowMessage("Ошибка при изменении переходов: " + ex.Message, "Ошибка");
                await RefreshAsync();
            }
        }
    }
}
