using C1.Win.TreeView;
using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.WhDocument;
using GrpcWinForms.Controls.TreeBox;
using GrpcWinForms.Objects.DocumentTypes.Models;
using GrpcWinForms.Objects.DocumentTypes.Repositories;
using GrpcWinForms.Objects.WhDocuments.Models;
using GrpcWinForms.Objects.WhDocuments.Repositories;
using GrpcWinForms.Objects.WhDocuments.Views;
using GrpcWinForms.Objects.WhDocuments.WhDocumentView;
using GrpcWinForms.Objects.Stocks.Repositories;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;
using GrpcWinForms.Models;

namespace GrpcWinForms.Objects.WhDocuments.Presenters
{
    public class WhDocumentsPresenter : IDisposable
    {
        private IWhDocuments _view;

        /// <summary>Типы документов списка (ветка Type), с формой документа. Заполняется при загрузке дерева типов.</summary>
        private readonly List<DocumentType> _documentTypes = new();

        /// <summary>Типы веток «Приходные» и «Расходные» — для колонок «Приход» / «Расход». Загружаются один раз.</summary>
        private HashSet<int>? _incomingTypeIds;
        private HashSet<int>? _outgoingTypeIds;

        /// <summary>Документ, строки которого показаны внизу, и номер последнего запроса строк.</summary>
        private int _linesDocumentId = -1;
        private int _linesRequest;

        public WhDocumentsPresenter(IWhDocuments view)
        {
            _view = view ?? throw new ArgumentNullException(nameof(view));

            _view.CreateRequested += (s, e) => OnCreateRequested();
            _view.EditRequested += (s, e) => OnEditRequested();
            _view.DeleteRequested += async (s, e) => await OnDeleteRequestedAsync();
            _view.RefreshRequested += (s, e) => LoadWhDocuments();
            _view.StatusesRequested += (s, e) => OnStatusesRequested();
            _view.CurrentDocumentChanged += async (s, e) => await LoadLinesAsync();

            WhDocumentEventService.Instance.WhDocumentChanged += OnWhDocumentChanged;
        }

        /// <summary>Отписка от событий документов (вызывается при закрытии формы списка).</summary>
        public void Dispose()
        {
            WhDocumentEventService.Instance.WhDocumentChanged -= OnWhDocumentChanged;
        }

        #region Создание и редактирование документов

        /// <summary>
        /// Новый документ: если у ветки один тип с формой — сразу открывается его форма,
        /// если несколько — пользователь выбирает тип.
        /// </summary>
        private void OnCreateRequested()
        {
            List<DocumentType> types = _documentTypes.Where(WhDocumentFormFactory.HasForm).ToList();
            if (types.Count == 0)
            {
                _view.ShowMessage("Для документов этого вида не задана форма (поле «Форма» в справочнике типов документов).", "Новый документ");
                return;
            }

            if (types.Count == 1)
                CreateDocument(types[0]);
            else
                _view.ChooseDocumentType(types, CreateDocument);
        }

        private void CreateDocument(DocumentType type)
        {
            _view.OpenDocument(new WhDocument { Type = type }, isNew: true);
        }

        /// <summary>Открывает документ текущей строки в форме его типа.</summary>
        private void OnEditRequested()
        {
            WhDocument? current = _view.CurrentDocument;
            if (current == null)
            {
                _view.ShowMessage("Выберите документ.", "Редактирование");
                return;
            }

            // Полный тип (с формой) берём из загруженного дерева типов
            WhDocument document = current.Clone();
            document.Type = _documentTypes.FirstOrDefault(t => t.Id == current.Type?.Id) ?? current.Type;

            _view.OpenDocument(document, isNew: false);
        }

        /// <summary>Форма статусов документа текущей строки. Строку переизобразит событие Updated.</summary>
        private void OnStatusesRequested()
        {
            WhDocument? current = _view.CurrentDocument;
            if (current == null)
            {
                _view.ShowMessage("Выберите документ.", "Статусы документа");
                return;
            }

            WhDocument document = current.Clone();
            document.Type = _documentTypes.FirstOrDefault(t => t.Id == current.Type?.Id) ?? current.Type;
            _view.EditStatuses(document);
        }

        #endregion

        #region Строки текущего документа

        /// <summary>
        /// Показывает строки документа текущей строки списка (в списке строк нет — читаем документ).
        /// Ответ на устаревший запрос (пользователь уже перешёл на другую строку) отбрасывается.
        /// </summary>
        private async Task LoadLinesAsync(bool force = false)
        {
            WhDocument? current = _view.CurrentDocument;
            int id = current?.Id ?? 0;
            if (!force && id == _linesDocumentId) return;
            _linesDocumentId = id;

            int request = ++_linesRequest;
            if (id <= 0)
            {
                _view.Lines = new System.ComponentModel.BindingList<WhDocumentLineRow>();
                return;
            }

            Utils.SetBusy(true, _view);
            try
            {
                WhDocument document = await WhDocumentsRepository.GetAsync(id);
                if (request != _linesRequest) return;
                ShowLines(document);
            }
            catch (Exception ex)
            {
                if (request != _linesRequest) return;
                _linesDocumentId = -1;           // повторный переход на строку повторит запрос
                _view.Lines = new System.ComponentModel.BindingList<WhDocumentLineRow>();
                Utils.SetBusy(false, _view);
                _view.ShowMessage("Ошибка при получении строк документа: " + ex.Message, "Складские документы");
            }
            finally
            {
                if (request == _linesRequest) Utils.SetBusy(false, _view);
            }
        }

        private void ShowLines(WhDocument document)
        {
            _view.Lines = new System.ComponentModel.BindingList<WhDocumentLineRow>(
                document.Lines.OrderBy(l => l.Order).Select(l => new WhDocumentLineRow(l)).ToList());
        }

        #endregion

        #region Удаление

        /// <summary>
        /// Удаляет помеченные документы (нет пометок — документ текущей строки) одним вызовом.
        /// Удалённые убираются из всех открытых списков через событие Deleted;
        /// о не удалённых сообщается с причиной.
        /// </summary>
        private async Task OnDeleteRequestedAsync()
        {
            try
            {
                List<WhDocument> documents = _view.MarkedDocuments.ToList();
                if (documents.Count == 0 && _view.CurrentDocument != null)
                    documents.Add(_view.CurrentDocument);
                if (documents.Count == 0)
                {
                    _view.ShowMessage("Выберите или пометьте документы.", "Удаление");
                    return;
                }

                string question = documents.Count == 1
                    ? $"Удалить документ «{Caption(documents[0])}»?"
                    : $"Удалить помеченные документы ({documents.Count})?";
                if (!_view.Confirm(question, "Удаление")) return;

                List<UndeletedItem> undeleted;
                Utils.SetBusy(true, _view);
                try
                {
                    undeleted = await WhDocumentsRepository.DeleteAsync(documents.Select(d => d.Id));
                }
                finally
                {
                    Utils.SetBusy(false, _view);
                }
                var undeletedIds = undeleted.Select(u => u.Id).ToHashSet();

                foreach (WhDocument document in documents.Where(d => !undeletedIds.Contains(d.Id)))
                    WhDocumentEventService.Instance.RaiseWhDocumentChanged(document, WhDocumentChangeType.Deleted);

                _view.ClearMarks();

                if (undeleted.Count > 0)
                {
                    var lines = undeleted.Select(u =>
                    {
                        WhDocument? d = documents.FirstOrDefault(x => x.Id == u.Id);
                        string name = d != null ? Caption(d) : $"Id {u.Id}";
                        return string.IsNullOrWhiteSpace(u.Reason) ? name : $"{name}: {u.Reason}";
                    });
                    _view.ShowMessage("Не удалены:\n" + string.Join("\n", lines)
                        + "\n\nУдалить можно только черновик, на который не ссылаются другие документы.", "Удаление");
                }
            }
            catch (Exception ex)
            {
                _view.ShowMessage("Ошибка при удалении: " + ex.Message, "Удаление");
            }
        }

        private static string Caption(WhDocument d) =>
            $"{d.Type?.Name} № {d.Number} от {d.Date?.ToDateTime().ToLocalTime():d}".Trim();

        #endregion

        #region Переизображение изменённых документов

        private void OnWhDocumentChanged(object? sender, WhDocumentChangedEventArgs e)
        {
            _view.RunOnUiThread(() => HandleWhDocumentChange(e));
        }

        private void HandleWhDocumentChange(WhDocumentChangedEventArgs e)
        {
            WhDocument document = e.Document;
            if (document == null) return;

            var list = _view.Documents;
            if (list == null) return;

            int index = -1;
            for (int i = 0; i < list.Count; i++)
                if (list[i].Id == document.Id) { index = i; break; }

            switch (e.ChangeType)
            {
                case WhDocumentChangeType.Created:
                    // Новый документ показываем, только если его тип входит в ветку этого списка
                    if (index >= 0) list[index] = ToRow(document);
                    else if (BelongsToList(document)) list.Insert(0, ToRow(document));
                    break;

                case WhDocumentChangeType.Updated:
                    if (index >= 0)
                    {
                        if (BelongsToList(document)) list[index] = ToRow(document);
                        else list.RemoveAt(index);
                    }
                    // Сохранённый документ приходит полностью (со строками): обновляем нижнюю панель
                    if (document.Id == _linesDocumentId && _view.CurrentDocument?.Id == document.Id)
                    {
                        ++_linesRequest;
                        ShowLines(document);
                    }
                    break;

                case WhDocumentChangeType.Deleted:
                    if (index >= 0) list.RemoveAt(index);
                    break;
            }
        }

        /// <summary>Тип документа входит в ветку типов, загруженную для этого списка.</summary>
        private bool BelongsToList(WhDocument document) =>
            document.Type != null && _documentTypes.Any(t => t.Id == document.Type.Id);

        #endregion

        /// <summary>Загружает список по фильтрам формы.</summary>
        public async void LoadWhDocuments()
        {
            try
            {
                Utils.SetBusy(true, _view);
                await LoadDirectionsAsync();

                var filter = new WhDocumentFilterRequest
                {
                    TypeCode = _view.FilterType?.Code ?? _view.Type?.Code ?? "WhDocuments",
                    ContragentFromId = _view.FilterContragentFromId,
                    ContragentToId = _view.FilterContragentToId,
                    LocationFromId = _view.FilterLocationFromId,
                    LocationToId = _view.FilterLocationToId,
                    Number = _view.FilterNumber ?? string.Empty
                };

                SmartLib.Period? period = _view.Period?.Period;
                if (period != null)
                {
                    filter.DateFrom = ToTimestamp(period.From.Date);
                    filter.DateTo = ToTimestamp(period.To.Date);
                }

                List<WhDocument> documents = await WhDocumentsRepository.GetListAsync(filter);
                _view.Documents = new System.ComponentModel.BindingList<WhDocumentRow>(documents.Select(ToRow).ToList());
            }
            catch (Exception ex)
            {
                Utils.SetBusy(false, _view);
                _view.ShowMessage("Ошибка при загрузке документов: " + ex.Message, "Складские документы");
            }
            finally
            {
                Utils.SetBusy(false, _view);
            }
        }

        private WhDocumentRow ToRow(WhDocument document)
        {
            int typeId = document.Type?.Id ?? 0;
            return new WhDocumentRow(document,
                _incomingTypeIds?.Contains(typeId) == true,
                _outgoingTypeIds?.Contains(typeId) == true);
        }

        /// <summary>Типы веток «Приходные» (WhIncoming) и «Расходные» (WhOutgoing).</summary>
        private async Task LoadDirectionsAsync()
        {
            if (_incomingTypeIds != null && _outgoingTypeIds != null) return;
            var repository = new DocumentTypesRepository();
            _incomingTypeIds = (await repository.GetBranchAsync("WhIncoming", DocumentTypeFieldMasks.Tree)).Select(t => t.Id).ToHashSet();
            _outgoingTypeIds = (await repository.GetBranchAsync("WhOutgoing", DocumentTypeFieldMasks.Tree)).Select(t => t.Id).ToHashSet();
        }

        private static Google.Protobuf.WellKnownTypes.Timestamp ToTimestamp(DateTime local) =>
            Google.Protobuf.WellKnownTypes.Timestamp.FromDateTime(DateTime.SpecifyKind(local, DateTimeKind.Local).ToUniversalTime());

        /// <summary>
        /// Возвращает список мест хранения в виде дерева (TreePlace) от переданного места.
        /// </summary>
        /// <param name="place">Место (global_db.locations), для которого нужны все вложенные места хранения.</param>
        /// <returns>Список объектов TreePlace, представляющих дерево мест хранения от этого места.</returns>
        public async Task<List<TreePlace>> GetPlace(Location place)
        {
            try
            {
                List<Location> places = await StocksReposirory.GetPlacesAsync(place?.Id ?? 0);

                List<TreePlace> items = new List<TreePlace>();
                foreach (Location p in places)
                {
                    items.Add(new TreePlace()
                    {
                        Id = p.Id,
                        ParentId = p.ParentId,
                        Name = p.Name
                    });
                }
                return items;

            } catch (Exception ex)
            {
                MessageBox.Show(ex.Message);
            }
            return new List<TreePlace>();
        }

        public async Task<List<TreeWhDocType>> GetWhDocTypes(DocumentType type)
        {
            try
            {
                if (type == null) type = new() { Code = "WhDocuments" };
                List<TreeDocumentType> items = (await new DocumentTypesRepository().GetBranchAsync(type.Code, DocumentTypeFieldMasks.Tree))
                    .Select(TreeDocumentType.From).ToList();
                List<TreeWhDocType> whDocTypes = new List<TreeWhDocType>();
                foreach (TreeDocumentType item in items)
                {
                    whDocTypes.Add(new TreeWhDocType
                    {
                        Id = item.Id,
                        ParentId = item.ParentId,
                        Name = item.Name,
                        DocumentType = new DocumentType
                        {
                            Id = item.Id,
                            Parent = item.Parent,
                            Code = item.Code,
                            Name = item.Name,
                            Form = item.Form ?? string.Empty
                        }
                    });
                }
                return whDocTypes;

            }
            catch (Exception ex)
            {
                MessageBox.Show(ex.Message);
            }
            return new List<TreeWhDocType>();
        }

        public async Task<List<TreeWhDocType>> GetChildsWhDocTypes(DocumentType type)
        {
            try
            {
                if (type == null) type = new() { Code = "WhDocuments" };
                List<TreeDocumentType> items = (await new DocumentTypesRepository().GetChildsAsync(type.Code, DocumentTypeFieldMasks.Tree))
                    .Select(TreeDocumentType.From).ToList();

                // Типы этого списка — для создания и открытия документов
                _documentTypes.Clear();
                _documentTypes.AddRange(items.Select(i => new DocumentType
                {
                    Id = i.Id,
                    Parent = i.Parent,
                    Code = i.Code,
                    Name = i.Name,
                    Form = i.Form ?? string.Empty
                }));
                List<TreeWhDocType> whDocTypes = new List<TreeWhDocType>();
                foreach (TreeDocumentType item in items)
                {
                    whDocTypes.Add(new TreeWhDocType
                    {
                        Id = item.Id,
                        ParentId = item.ParentId,
                        Name = item.Name,
                        DocumentType = new DocumentType
                        {
                            Id = item.Id,
                            Parent = item.Parent,
                            Code = item.Code,
                            Name = item.Name,
                            Form = item.Form ?? string.Empty
                        }
                    });
                }
                return whDocTypes;

            }
            catch (Exception ex)
            {
                MessageBox.Show(ex.Message);
            }
            return new List<TreeWhDocType>();
        }

    }
}
