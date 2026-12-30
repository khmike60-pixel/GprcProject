using Google.Protobuf.WellKnownTypes;
using GrpcCommonNet.Library.Common;
using GrpcWinForms.Objects.DocumentTypes.Models;
using GrpcWinForms.Objects.DocumentTypes.Repositories;
using GrpcWinForms.Objects.DocumentTypes.Views;

namespace GrpcWinForms.Objects.DocumentTypes.Presenters
{
    public class DocumentTypesPresenter
    {
        private readonly IDocumentTypesView view;
        private readonly IDocumentTypesRepository repository;

        public DocumentTypesPresenter(IDocumentTypesView view)
            : this(view, new DocumentTypesRepository())
        {
        }

        public DocumentTypesPresenter(IDocumentTypesView view, IDocumentTypesRepository repository)
        {
            this.view = view ?? throw new ArgumentNullException(nameof(view));
            this.repository = repository ?? throw new ArgumentNullException(nameof(repository));

            this.view.ViewLoaded += (s, e) => SafeAsync.Run(this.view, RefreshAsync);
            this.view.RefreshRequested += (s, e) => SafeAsync.Run(this.view, RefreshAsync);
            this.view.ItemDoubleClicked += OnItemDoubleClicked;

            this.view.CreateRequested += (s, e) => SafeAsync.Run(this.view, CreateAsync);
            this.view.EditRequested += (s, e) => SafeAsync.Run(this.view, EditAsync);
            this.view.DeleteRequested += (s, e) => SafeAsync.Run(this.view, DeleteAsync);
            this.view.NodeMoved += (s, e) => SafeAsync.Run(this.view, () => MoveAsync(e.Id, e.NewParentId));
            this.view.StatusesRequested += OnStatusesRequested;
        }

        public async Task RefreshAsync()
        {
            view.ShowLoading(true);
            try
            {
                List<DocumentType> types = await repository.GetBranchAsync(view.HeadCode, DocumentTypeFieldMasks.Full);
                view.ShowTree(types.Select(TreeDocumentType.From).ToList());
            }
            catch (Exception ex)
            {
                view.ShowMessage("Ошибка при получении данных: " + ex.Message, "Ошибка");
            }
            finally
            {
                view.ShowLoading(false);
            }
        }

        /// <summary>Новый тип создаётся потомком текущего (или в корне, если текущего нет).</summary>
        private async Task CreateAsync()
        {
            TreeDocumentType? parent = view.CurrentItem;
            var draft = new DocumentType
            {
                Name = "Новый тип документа",
                Parent = parent == null ? new Tree() : new Tree { Id = parent.Id, Name = parent.Name },
                DocKind = parent?.DocKind ?? string.Empty      // подчинённый тип наследует вид родителя
            };

            // Если сервер вернул ошибку, форма открывается снова с введёнными данными
            while (true)
            {
                DocumentType? edited = view.EditDocumentType(draft, isNew: true);
                if (edited == null) return;

                try
                {
                    DocumentType created = await repository.CreateAsync(edited);
                    if (!view.InsertChildOfCurrent(TreeDocumentType.From(created)))
                        await RefreshAsync();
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
            TreeDocumentType? current = view.CurrentItem;
            if (current == null)
            {
                view.ShowMessage("Выберите тип документа.", "Редактирование");
                return;
            }

            // Берём полную актуальную запись с сервера
            DocumentType draft = await repository.GetAsync(current.Id);

            while (true)
            {
                DocumentType? edited = view.EditDocumentType(draft, isNew: false);
                if (edited == null) return;

                try
                {
                    DocumentType saved = await repository.UpdateAsync(edited);
                    view.ReplaceCurrent(TreeDocumentType.From(saved));
                    return;
                }
                catch (Exception ex)
                {
                    view.ShowMessage(ex.Message, "Ошибка");
                    draft = edited;
                }
            }
        }

        /// <summary>Удаляет отмеченные строки, а если отметок нет — текущую.</summary>
        private async Task DeleteAsync()
        {
            List<TreeDocumentType> items = view.CheckedItems.ToList();
            if (items.Count == 0 && view.CurrentItem != null)
                items.Add(view.CurrentItem);

            if (items.Count == 0)
            {
                view.ShowMessage("Выберите тип документа.", "Удаление");
                return;
            }

            string question = items.Count == 1
                ? $"Удалить тип документа «{items[0].Name}»?"
                : $"Удалить выбранные типы документов ({items.Count})?";
            if (!view.Confirm(question, "Удаление")) return;

            try
            {
                List<UndeletedItem> undeleted = await repository.DeleteAsync(items.Select(i => i.Id));
                var undeletedIds = new HashSet<int>(undeleted.Select(u => u.Id));

                view.RemoveItems(items.Where(i => !undeletedIds.Contains(i.Id)).Select(i => i.Id));

                if (undeleted.Count > 0)
                {
                    var names = items.ToDictionary(i => i.Id, i => i.Name);
                    string details = string.Join(Environment.NewLine, undeleted.Select(u =>
                        $"«{(names.TryGetValue(u.Id, out var name) ? name : u.Id.ToString())}»: {u.Reason}"));
                    view.ShowMessage(
                        $"Не удалено {undeleted.Count} из {items.Count}:{Environment.NewLine}{details}",
                        "Удаление");
                }
            }
            catch (Exception ex)
            {
                view.ShowMessage("Ошибка при удалении: " + ex.Message, "Ошибка");
            }
        }

        /// <summary>
        /// Узел уже перенесён в гриде; после сохранения обновляются пути ветки. Если сервер отказал, показываем причину и перечитываем дерево.
        /// </summary>
        private async Task MoveAsync(int id, int newParentId)
        {
            try
            {
                DocumentType moved = await repository.MoveAsync(id, newParentId);
                view.UpdateMoved(TreeDocumentType.From(moved));
            }
            catch (Exception ex)
            {
                view.ShowMessage("Ошибка при перемещении: " + ex.Message, "Ошибка");
                await RefreshAsync();
            }
        }

        private void OnItemDoubleClicked(object? sender, EventArgs e)
        {
            if (!view.DialogMode) return;

            TreeDocumentType? current = view.CurrentItem;
            if (current == null) return;

            // Выбрать можно только тип, для которого есть форма документа
            if (string.IsNullOrEmpty(current.Form))
            {
                view.ShowMessage("Данный тип выбрать нельзя.", "Предупреждение");
                return;
            }

            view.SelectedItem = new DocumentType
            {
                Id = current.Id,
                Code = current.Code ?? string.Empty,
                Name = current.Name ?? string.Empty,
                Form = current.Form,
                Data = current.Data ?? new Struct()
            };
            view.CloseWithResult(System.Windows.Forms.DialogResult.OK);
        }

        private void OnStatusesRequested(object? sender, EventArgs e)
        {
            TreeDocumentType? current = view.CurrentItem;
            if (current == null)
            {
                view.ShowMessage("Выберите тип документа.", "Статусы");
                return;
            }

            view.ShowStatuses(current);
        }
    }
}
