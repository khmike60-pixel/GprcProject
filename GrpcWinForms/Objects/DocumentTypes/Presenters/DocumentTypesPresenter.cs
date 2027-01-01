using Google.Protobuf.WellKnownTypes;
using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.DocumentStatus;
using GrpcWinForms.Models;
using GrpcWinForms.Objects.DocumentTypes.Models;
using GrpcWinForms.Objects.DocumentTypes.Repositories;
using GrpcWinForms.Objects.DocumentTypes.Views;

namespace GrpcWinForms.Objects.DocumentTypes.Presenters
{
    public class DocumentTypesPresenter
    {
        private readonly IDocumentTypesView view;
        private readonly IDocumentTypesRepository repository;
        private readonly IDocumentStatusesRepository statuses = new DocumentStatusesRepository();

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
            this.view.StatusesRequested += (s, e) => ShowStatuses();
            this.view.TransferRequested += (s, e) => SafeAsync.Run(this.view, TransferAsync);
            this.view.StateRequested += (s, e) => SafeAsync.Run(this.view, () => SetStateAsync(e.Approve, e.Value));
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

        private void ShowStatuses()
        {
            TreeDocumentType? current = view.CurrentItem;
            if (current == null || current.Id == 0)
            {
                view.ShowMessage("Выберите тип документа.", "Статусы");
                return;
            }

            view.ShowStatuses(current);
        }

        /// <summary>
        /// «Утвердить» (approve) или «Проверить» для отмеченных типов, а без отметок — для текущего;
        /// value = false — снять. Типы, где отметка уже такая, пропускаются: её автор и дата не меняются.
        /// </summary>
        private async Task SetStateAsync(bool approve, bool value)
        {
            string caption = approve ? "Утверждение" : "Проверка";
            List<TreeDocumentType> selected = view.CheckedItems.Where(i => i.Id != 0).ToList();
            if (selected.Count == 0 && view.CurrentItem is { Id: not 0 } current) selected.Add(current);
            if (selected.Count == 0)
            {
                view.ShowMessage("Выберите тип документа.", caption);
                return;
            }

            List<TreeDocumentType> items = selected.Where(i => (approve ? i.IsApproved : i.IsChecked) != value).ToList();
            if (items.Count == 0)
            {
                string state = approve ? (value ? "уже утверждены" : "не утверждены") : (value ? "уже проверены" : "не проверены");
                view.ShowMessage($"Типы документов {state}.", caption);
                return;
            }

            string action = approve ? (value ? "Утвердить" : "Снять утверждение:") : (value ? "Проверить" : "Снять проверку:");
            string what = items.Count == 1 ? $"тип «{items[0].Name}»" : $"отмеченные типы ({items.Count})";
            bool stillLocked = items.Any(i => approve ? i.IsChecked : i.IsApproved);     // осталась другая отметка
            string note = Environment.NewLine + (value
                ? "Изменить и удалить тип, его статусы и переходы будет нельзя."
                : stillLocked
                    ? $"Чтобы изменить тип, снимите ещё и {(approve ? "проверку" : "утверждение")}."
                    : "Тип, его статусы и переходы снова можно будет изменить.");
            if ((approve || items.Count > 1) && !view.Confirm($"{action} {what}?{note}", caption)) return;

            string error;
            try
            {
                List<DocumentType> saved;
                using (Utils.Busy(view)) saved = await repository.SetStateAsync(items.Select(i => i.Id), approve, value);
                view.ReplaceItems(saved.Select(TreeDocumentType.From));
                return;
            }
            catch (Exception ex)
            {
                error = ex.Message;
            }
            view.ShowMessage(error, "Ошибка");
        }

        /// <summary>
        /// «Перенос статусов»: статусы и переходы текущего типа — в типы того же вида, которые отметит
        /// пользователь. Сервер меняет все типы или ни одного.
        /// </summary>
        private async Task TransferAsync()
        {
            const string caption = "Перенос статусов";
            TreeDocumentType? source = view.CurrentItem;
            if (source == null || source.Id == 0)
            {
                view.ShowMessage("Выберите тип, статусы которого нужно перенести.", caption);
                return;
            }
            if (source.BaseTypeId != 0)
            {
                view.ShowMessage("У представления нет своих статусов: выберите основной тип.", caption);
                return;
            }

            // Весь справочник: в форме может быть открыта только одна ветка
            List<DocumentType> types;
            using (Utils.Busy(view)) types = await repository.GetBranchAsync(string.Empty, DocumentTypeFieldMasks.Full);
            List<TreeDocumentType> sameKind = types.Select(TreeDocumentType.From)
                .Where(t => (t.DocKind ?? string.Empty) == (source.DocKind ?? string.Empty)).ToList();

            StatusTransferChoice? choice = view.ChooseTransferTargets(source, sameKind);
            if (choice == null) return;

            string error;
            try
            {
                List<StatusTransferItem> result;
                using (Utils.Busy(view))
                {
                    result = await statuses.TransferAsync(source.Id, choice.TypeIds, choice.WithNames);
                }
                view.ShowMessage(TransferReport(source, result), caption);
                return;
            }
            catch (Exception ex)
            {
                error = ex.Message;
            }
            view.ShowMessage("Статусы не перенесены: " + error, "Ошибка");
        }

        private static string TransferReport(TreeDocumentType source, List<StatusTransferItem> items)
        {
            var lines = new List<string> { $"Статусы типа «{source.Name}» перенесены. Типов: {items.Count}." };
            int created = items.Sum(i => i.Created), deleted = items.Sum(i => i.Deleted);
            if (created > 0) lines.Add($"Создано дополнительных статусов: {created}.");
            if (deleted > 0) lines.Add($"Удалено лишних статусов: {deleted}.");

            List<StatusTransferItem> kept = items.Where(i => i.Kept.Length > 0).ToList();
            if (kept.Count > 0)
            {
                lines.Add(string.Empty);
                lines.Add("Остались без переходов: эти статусы есть у документов или в их истории.");
                lines.AddRange(kept.Select(i => $"• {i.DocumentTypeName}: {i.Kept}"));
            }
            return string.Join(Environment.NewLine, lines);
        }
    }
}
