using GrpcCommonNet.Library.Common;
using GrpcWinForms.Objects.DocumentTypes.Repositories;
using GrpcWinForms.Objects.DocumentTypes.Views;
using System.ComponentModel;

namespace GrpcWinForms.Objects.DocumentTypes.Presenters
{
    public class DocumentStatusesPresenter
    {
        private readonly IDocumentStatusesView view;
        private readonly IDocumentStatusesRepository repository;

        public DocumentStatusesPresenter(IDocumentStatusesView view)
            : this(view, new DocumentStatusesRepository())
        {
        }

        public DocumentStatusesPresenter(IDocumentStatusesView view, IDocumentStatusesRepository repository)
        {
            this.view = view ?? throw new ArgumentNullException(nameof(view));
            this.repository = repository ?? throw new ArgumentNullException(nameof(repository));

            this.view.ViewLoaded += (s, e) => SafeAsync.Run(this.view, RefreshAsync);
            this.view.RefreshRequested += (s, e) => SafeAsync.Run(this.view, RefreshAsync);

            this.view.CreateRequested += (s, e) => SafeAsync.Run(this.view, CreateAsync);
            this.view.EditRequested += (s, e) => SafeAsync.Run(this.view, EditAsync);
            this.view.DeleteRequested += (s, e) => SafeAsync.Run(this.view, DeleteAsync);

            this.view.TransitionsChangeRequested += (s, e) => SafeAsync.Run(this.view, () => ChangeTransitionsAsync(e));
            this.view.TransitionsMatrixRequested += (s, e) => SafeAsync.Run(this.view, ShowTransitionsMatrixAsync);
        }

        /// <summary>Полная перезагрузка списка — только при открытии формы и по кнопке «Обновить».</summary>
        public async Task RefreshAsync()
        {
            try
            {
                List<DocumentStatus> statuses = await repository.GetByTypeAsync(view.DocumentTypeId);
                view.Statuses = new BindingList<DocumentStatus>(statuses);
                view.Transitions = await repository.GetTransitionsAsync(view.DocumentTypeId);
            }
            catch (Exception ex)
            {
                view.ShowMessage("Ошибка при получении данных: " + ex.Message, "Ошибка");
            }
        }

        private async Task CreateAsync()
        {
            if (view.IsView)
            {
                view.ShowMessage("У представления нет своих статусов: статус добавляется основному типу.", "Новый статус");
                return;
            }

            var draft = new DocumentStatus
            {
                DocumentTypeId = view.DocumentTypeId,
                Order = view.NextOrder
            };

            // Если сервер вернул ошибку, форма открывается снова с введёнными данными
            while (true)
            {
                DocumentStatus? edited = view.EditStatus(draft, isNew: true);
                if (edited == null) return;

                try
                {
                    DocumentStatus created = await repository.CreateAsync(edited);
                    view.InsertStatusBeforeCurrent(created);
                    return;
                }
                catch (Exception ex)
                {
                    view.ShowMessage(ex.Message, "Ошибка");
                    draft = edited;
                }
            }
        }

        private async Task EditAsync()
        {
            DocumentStatus? current = view.CurrentStatus;
            if (current == null)
            {
                view.ShowMessage("Выберите статус.", "Редактирование");
                return;
            }

            DocumentStatus draft = current;

            while (true)
            {
                DocumentStatus? edited = view.EditStatus(draft, isNew: false, viewName: view.IsView);
                if (edited == null) return;

                try
                {
                    DocumentStatus saved = await repository.UpdateAsync(edited, view.IsView ? view.DocumentTypeId : 0);
                    view.ReplaceStatus(current, saved);
                    return;
                }
                catch (Exception ex)
                {
                    view.ShowMessage(ex.Message, "Ошибка");
                    draft = edited;
                }
            }
        }

        /// <summary>Удаляет отмеченные строки, а если отметок нет — текущую; всегда одним вызовом со списком.</summary>
        private async Task DeleteAsync()
        {
            if (view.IsView)
            {
                view.ShowMessage("У представления нет своих статусов: статусы удаляются у основного типа.", "Удаление");
                return;
            }

            List<DocumentStatus> items = view.CheckedStatuses.ToList();
            if (items.Count == 0 && view.CurrentStatus != null)
                items.Add(view.CurrentStatus);

            if (items.Count == 0)
            {
                view.ShowMessage("Выберите статус.", "Удаление");
                return;
            }

            var bases = items.Where(i => i.IsBase).ToList();
            if (bases.Count > 0)
            {
                view.ShowMessage("Базовые статусы не удаляются: " + string.Join(", ", bases.Select(b => "«" + b.Name + "»")) + ".", "Удаление");
                items = items.Where(i => !i.IsBase).ToList();
                if (items.Count == 0) return;
            }

            string question = items.Count == 1
                ? $"Удалить статус «{items[0].Name}»?"
                : $"Удалить выбранные статусы ({items.Count})?";
            if (!view.Confirm(question, "Удаление")) return;

            try
            {
                List<UndeletedItem> undeleted = await repository.DeleteAsync(items.Select(i => i.Id));
                var undeletedIds = new HashSet<int>(undeleted.Select(u => u.Id));

                view.RemoveStatuses(items.Where(i => !undeletedIds.Contains(i.Id)).ToList());

                // Переходы удалённых статусов удалились вместе с ними
                await ReloadTransitionsAsync();

                if (undeleted.Count > 0)
                {
                    var names = items.ToDictionary(i => i.Id, i => i.Name);
                    string details = string.Join(Environment.NewLine, undeleted.Select(u =>
                        $"«{(names.TryGetValue(u.Id, out var name) ? name : u.Id.ToString())}»: {u.Reason}"));
                    view.ShowMessage(
                        $"Не все данные были удалены: не удалено {undeleted.Count} из {items.Count}:{Environment.NewLine}{details}",
                        "Удаление");
                }
            }
            catch (Exception ex)
            {
                view.ShowMessage("Ошибка при удалении: " + ex.Message, "Ошибка");
            }
        }

        /// <summary>Сохраняет переходы из статуса сразу после изменения в колонке «Следующие».</summary>
        private async Task ChangeTransitionsAsync(TransitionsChangedEventArgs e)
        {
            try
            {
                List<DocumentStatusTransition> saved = await repository.SetTransitionsAsync(
                    view.DocumentTypeId, e.FromStatusId, e.ToStatusIds, e.SystemIdsToSave(view.CurrentTransitions));
                view.ReplaceTransitionsFrom(e.FromStatusId, saved);
            }
            catch (Exception ex)
            {
                view.ShowMessage("Ошибка при изменении переходов: " + ex.Message, "Ошибка");
                await ReloadTransitionsAsync();
            }
        }

        /// <summary>Схема переходов меняет переходы сама; после её закрытия перечитываем их.</summary>
        private async Task ShowTransitionsMatrixAsync()
        {
            view.ShowTransitionsMatrix();
            await ReloadTransitionsAsync();
        }

        private async Task ReloadTransitionsAsync()
        {
            try
            {
                view.Transitions = await repository.GetTransitionsAsync(view.DocumentTypeId);
            }
            catch (Exception ex)
            {
                view.ShowMessage("Ошибка при получении переходов: " + ex.Message, "Ошибка");
            }
        }
    }
}
