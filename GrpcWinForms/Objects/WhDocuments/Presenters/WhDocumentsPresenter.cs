using GrpcWinForms.Controls.PermissionManager;
using C1.Win.TreeView;
using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.WhDocument;
using GrpcWinForms.Controls.TreeBox;
using GrpcWinForms.Objects.DocumentTypes.Models;
using GrpcWinForms.Objects.DocumentTypes.Repositories;
using GrpcWinForms.Objects.WhDocuments.Models;
using GrpcWinForms.Objects.WhDocuments.WhDocumentView.Controls;
using GrpcWinForms.Objects.WhDocuments.Repositories;
using GrpcWinForms.Objects.WhDocuments.Views;
using GrpcWinForms.Objects.WhDocuments.WhDocumentView;
using GrpcWinForms.Objects.Locations.Repositories;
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

        /// <summary>Виды документов списка, которые пользователь может создавать, править и удалять (хотя бы на одном складе).</summary>
        private HashSet<string> _editableTypes = new();

        /// <summary>Типы веток «Приходные» и «Расходные» — для колонок «Приход» / «Расход». Загружаются один раз.</summary>
        private HashSet<int>? _incomingTypeIds;
        private HashSet<int>? _outgoingTypeIds;

        /// <summary>
        /// Ордер-представление списка (тип с Base_Type_Id), если список загружен по нему: в списке документы
        /// базового типа без черновиков, наименования статусов и форма — представления. null — обычный список.
        /// </summary>
        private DocumentType? _listView;

        /// <summary>Фильтр, по которому загружен список: по нему перечитываются строки изменённого документа.</summary>
        private WhDocumentFilterRequest? _filter;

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
            if (_listView != null)
            {
                _view.ShowMessage("Документ создаётся в заявке, а не в ордере.", "Новый документ");
                return;
            }

            // Ордер-представления — не самостоятельные типы: документы в них не создаются.
            // Документы, которые создаёт система, пользователь не создаёт.
            List<DocumentType> types = _documentTypes
                .Where(t => t.BaseTypeId <= 0 && !SystemCreatedTypeCodes.Contains(t.Code) && WhDocumentFormFactory.HasForm(t))
                .ToList();
            if (types.Count == 0 && _documentTypes.Any(t => SystemCreatedTypeCodes.Contains(t.Code)))
            {
                _view.ShowMessage("Документы этого вида создаёт система.", "Новый документ");
                return;
            }
            if (types.Count == 0)
            {
                _view.ShowMessage("Для документов этого вида не задана форма (поле «Форма» в справочнике типов документов).", "Новый документ");
                return;
            }

            types = types.Where(t => _editableTypes.Contains(t.Code)).ToList();
            if (types.Count == 0)
            {
                _view.ShowMessage("Нет права создавать документы этого вида.", "Новый документ");
                return;
            }

            if (types.Count == 1)
                CreateDocument(types[0]);
            else
                _view.ChooseDocumentType(types, CreateDocument);
        }

        /// <summary>
        /// Типы, документы которых создаёт только система (в БД: у типа есть переходы, но нет ручного
        /// перехода из DRAFT — WhDoc_Create откажет). «Приём с другого склада» создаётся при подтверждении
        /// отгрузки на другой склад.
        /// </summary>
        private static readonly HashSet<string> SystemCreatedTypeCodes = new(StringComparer.OrdinalIgnoreCase)
        {
            "Order_TransferIn"
        };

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

            _view.OpenDocument(PrepareDocument(current), isNew: false);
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

            _view.EditStatuses(PrepareDocument(current));
        }

        /// <summary>
        /// Копия документа строки для формы: полный тип (с формой) из загруженного дерева типов
        /// и представление строки (у строки ордера — форма ордера и переходы ордера).
        /// </summary>
        private WhDocument PrepareDocument(WhDocument current)
        {
            WhDocument document = current.Clone();
            document.Type = _documentTypes.FirstOrDefault(t => t.Id == current.Type?.Id) ?? current.Type;
            // Строка ордера пришла с представлением; строка документа — без него
            if (current.View != null)
                document.View = _documentTypes.FirstOrDefault(t => t.Id == current.View.Id) ?? current.View;
            else
                document.View = null;
            return document;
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
            if (!force && id == _linesDocumentId)
            {
                ShowLinePlaces();                // заявка и её ордер — один документ, но место показывается только в ордере
                return;
            }
            _linesDocumentId = id;

            int request = ++_linesRequest;
            if (id <= 0)
            {
                _view.ShowLines(Array.Empty<WhDocumentLine>());
                return;
            }

            // Своя занятость у каждого запроса: прерванный (устаревший) тоже её освобождает
            IDisposable busy = Utils.Busy(_view);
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
                _view.ShowLines(Array.Empty<WhDocumentLine>());
                busy.Dispose();
                _view.ShowMessage("Ошибка при получении строк документа: " + ex.Message, "Складские документы");
            }
            finally
            {
                busy.Dispose();
            }
        }

        private void ShowLines(WhDocument document)
        {
            _view.ShowLines(document.Lines);
            ShowLinePlaces();
        }

        /// <summary>Колонка места хранения — по текущей строке списка, как в форме этого документа.</summary>
        private void ShowLinePlaces()
        {
            WhDocument? current = _view.CurrentDocument;
            DocumentType? type = current?.View ?? current?.Type;
            string? code = _documentTypes.FirstOrDefault(t => t.Id == type?.Id)?.Code ?? type?.Code;
            _view.LinePlaces = LinePlaceModes.Of(code);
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

                // Строки документа и его ордера — одна запись: удаляем один раз (показываем как документ)
                documents = documents.GroupBy(d => d.Id)
                    .Select(g => g.OrderBy(d => d.View == null ? 0 : 1).First())
                    .ToList();

                // В ордере документ не удаляется — только в заявке
                List<WhDocument> orders = documents.Where(d => d.View != null).ToList();
                if (orders.Count > 0)
                {
                    documents = documents.Where(d => d.View == null).ToList();
                    string text = "Ордер удалить нельзя: документ удаляется в заявке.\n"
                        + string.Join("\n", orders.Select(Caption));
                    if (documents.Count == 0)
                    {
                        _view.ShowMessage(text, "Удаление");
                        return;
                    }
                    _view.ShowMessage(text + "\n\nОстальные документы будут удалены после подтверждения.", "Удаление");
                }

                documents = await WithDeleteRightAsync(documents);
                if (documents.Count == 0) return;

                string question = documents.Count == 1
                    ? $"Удалить документ «{Caption(documents[0])}»?"
                    : $"Удалить помеченные документы ({documents.Count})?";
                if (!_view.Confirm(question, "Удаление")) return;

                List<UndeletedItem> undeleted;
                using (Utils.Busy(_view))
                    undeleted = await WhDocumentsRepository.DeleteAsync(documents.Select(d => d.Id));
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
                        + "\n\nДокумент не удаляется, если на него ссылаются другие документы.", "Удаление");
                }
            }
            catch (Exception ex)
            {
                _view.ShowMessage("Ошибка при удалении: " + ex.Message, "Удаление");
            }
        }

        /// <summary>
        /// Документы, которые пользователь вправе удалить (по складу и организации каждого).
        /// Об остальных сообщается.
        /// </summary>
        private async Task<List<WhDocument>> WithDeleteRightAsync(List<WhDocument> documents)
        {
            var allowed = new List<WhDocument>();
            var denied = new List<WhDocument>();
            using (Utils.Busy(_view))
            {
                // Права одинаковы у документов одного вида, складов и организаций: читаем один раз
                foreach (var group in documents.GroupBy(d => (d.Type?.Code, d.LocationFrom?.Id, d.LocationTo?.Id,
                                                              d.ContragentFrom?.Id, d.ContragentTo?.Id)))
                    ((await Rights.OfDocumentAsync(group.First())).CanEdit ? allowed : denied).AddRange(group);
            }

            if (denied.Count > 0)
                _view.ShowMessage("Нет права удалять:\n" + string.Join("\n", denied.Select(Caption))
                    + (allowed.Count > 0 ? "\n\nОстальные документы будут удалены после подтверждения." : string.Empty), "Удаление");
            return allowed;
        }

        private static string Caption(WhDocument d) =>
            $"{(d.View ?? d.Type)?.Name} № {d.Number} от {d.Date?.ToDateTime().ToLocalTime():d}".Trim();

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

            switch (e.ChangeType)
            {
                case WhDocumentChangeType.Created:
                case WhDocumentChangeType.Updated:
                    // Строки документа в этом списке (документ и его ордер) перечитываем с сервера по фильтру списка:
                    // сервер решает, входит ли документ в список и какие у строк номер, дата и наименования статусов
                    _ = RefreshDocumentRowsAsync(document.Id);

                    // Сохранённый документ приходит полностью (со строками): обновляем нижнюю панель
                    if (e.ChangeType == WhDocumentChangeType.Updated
                        && document.Id == _linesDocumentId && _view.CurrentDocument?.Id == document.Id)
                    {
                        ++_linesRequest;
                        ShowLines(document);
                    }
                    break;

                case WhDocumentChangeType.Deleted:
                    RemoveRows(list.Where(r => r.Id == document.Id).ToList());
                    break;
            }
        }

        /// <summary>
        /// Удаляет строки из источника грида по одной (без полного обновления грида).
        /// Сначала курсор уводится с удаляемых строк: если удалять текущую строку, грид (SmartGrid,
        /// поправка курсора в зоне футеров) выбирает строку по старому номеру и падает при перерисовке.
        /// Удаляются все строки списка — тогда одно полное обновление.
        /// </summary>
        private void RemoveRows(ICollection<WhDocumentRow> rows)
        {
            var list = _view.Documents;
            if (list == null || rows.Count == 0) return;

            if (_view.MoveCurrentFrom(rows))
            {
                for (int i = list.Count - 1; i >= 0; i--)
                    if (rows.Contains(list[i])) list.RemoveAt(i);
            }
            else
            {
                // Других строк нет: убираем все без уведомлений по строкам
                list.RaiseListChangedEvents = false;
                try
                {
                    for (int i = list.Count - 1; i >= 0; i--)
                        if (rows.Contains(list[i])) list.RemoveAt(i);
                }
                finally
                {
                    list.RaiseListChangedEvents = true;
                    list.ResetBindings();
                }
            }
            _ = LoadLinesAsync();       // текущая строка могла смениться — строки внизу по новой текущей
        }

        /// <summary>
        /// Строки документа заменяются по месту: строка с тем же представлением — заменой элемента,
        /// лишние — удалением (RemoveRows), новые — вставкой перед строками документа,
        /// а у нового документа — перед текущей строкой.
        /// Грид целиком не обновляется.
        /// </summary>
        private void ReplaceDocumentRows(int documentId, List<WhDocumentRow> newRows)
        {
            var list = _view.Documents;
            if (list == null) return;

            static int Key(WhDocumentRow r) => r.Document.View?.Id ?? 0;
            var unused = new List<WhDocumentRow>(newRows);
            var stale = new List<WhDocumentRow>();

            foreach (WhDocumentRow old in list.Where(r => r.Id == documentId).ToList())
            {
                WhDocumentRow? match = unused.FirstOrDefault(n => Key(n) == Key(old));
                if (match != null)
                {
                    list[list.IndexOf(old)] = match;
                    unused.Remove(match);
                }
                else
                {
                    stale.Add(old);
                }
            }

            RemoveRows(stale);

            if (unused.Count > 0)
            {
                int position = -1;
                for (int i = 0; i < list.Count && position < 0; i++)
                    if (list[i].Id == documentId) position = i;

                if (position >= 0)
                {
                    foreach (WhDocumentRow row in unused) list.Insert(position++, row);
                }
                else
                {
                    // С последней: каждая встаёт перед текущей, порядок сохраняется
                    foreach (WhDocumentRow row in Enumerable.Reverse(unused)) _view.InsertBeforeCurrent(row);
                    _ = LoadLinesAsync();       // текущей стала новая строка
                }
            }
        }

        /// <summary>
        /// Заменяет строки документа (строку документа и строки его ордеров) строками, полученными с сервера
        /// по фильтру этого списка. Нет строк в ответе — документ из списка убирается.
        /// Новые строки встают на место прежних, у нового документа — перед текущей строкой.
        /// </summary>
        private async Task RefreshDocumentRowsAsync(int documentId)
        {
            if (_filter == null || documentId <= 0) return;
            IDisposable busy = Utils.Busy(_view);
            try
            {
                WhDocumentFilterRequest filter = _filter.Clone();
                filter.DocumentId = documentId;
                (List<WhDocument> documents, _) = await WhDocumentsRepository.GetListWithViewAsync(filter);

                _view.RunOnUiThread(() => ReplaceDocumentRows(documentId, documents.Select(ToRow).ToList()));
            }
            catch (Exception ex)
            {
                _view.RunOnUiThread(() =>
                {
                    busy.Dispose();
                    _view.ShowMessage("Ошибка при обновлении документа в списке: " + ex.Message, "Складские документы");
                });
            }
            finally
            {
                _view.RunOnUiThread(busy.Dispose);
            }
        }

        #endregion

        /// <summary>Загружает список по фильтрам формы.</summary>
        public async void LoadWhDocuments()
        {
            IDisposable busy = Utils.Busy(_view);
            try
            {
                await LoadDirectionsAsync();
                await LoadRightsAsync();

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

                (List<WhDocument> documents, DocumentType? listView) = await WhDocumentsRepository.GetListWithViewAsync(filter);
                _listView = listView != null && listView.Id > 0 ? listView : null;
                _filter = filter;
                _view.Documents = new System.ComponentModel.BindingList<WhDocumentRow>(documents.Select(ToRow).ToList());
                ShowDirectionColumns();
            }
            catch (Exception ex)
            {
                busy.Dispose();
                _view.ShowMessage("Ошибка при загрузке документов: " + ex.Message, "Складские документы");
            }
            finally
            {
                busy.Dispose();
            }
        }

        /// <summary>Права на виды документов списка: перечитываются при каждой загрузке («Обновить»).</summary>
        private async Task LoadRightsAsync()
        {
            IReadOnlyDictionary<string, int> rights = await Rights.GetAsync(_documentTypes.Select(t => Rights.CodeOf(t.Code)));

            // Создаются и удаляются только сами документы: виды-ордера и папки не в счёт
            _editableTypes = _documentTypes
                .Where(t => t.BaseTypeId <= 0 && WhDocumentFormFactory.HasForm(t)
                    && rights.TryGetValue(Rights.CodeOf(t.Code), out int value) && value >= Rights.Edit)
                .Select(t => t.Code).ToHashSet();
            _view.CreateEnabled = _editableTypes.Any(code => !SystemCreatedTypeCodes.Contains(code));
            _view.DeleteEnabled = _editableTypes.Count > 0;
        }

        private WhDocumentRow ToRow(WhDocument document)
        {
            int typeId = document.Type?.Id ?? 0;
            return new WhDocumentRow(document,
                _incomingTypeIds?.Contains(typeId) == true,
                _outgoingTypeIds?.Contains(typeId) == true);
        }

        /// <summary>
        /// Колонки «Приход» и «Расход» по типу списка: в расходных (ветка WhOutgoing) скрыт «Приход»,
        /// в приходных (WhIncoming) — «Расход»; в остальных списках видны обе.
        /// </summary>
        private void ShowDirectionColumns()
        {
            DocumentType? type = _view.FilterType ?? _view.Type;
            bool incoming = IsInBranch(type, "WhIncoming", _incomingTypeIds);
            bool outgoing = IsInBranch(type, "WhOutgoing", _outgoingTypeIds);
            _view.SetDirectionColumns(showIncome: !outgoing || incoming, showOutcome: !incoming || outgoing);
        }

        private static bool IsInBranch(DocumentType? type, string branchCode, HashSet<int>? branchIds) =>
            type != null && (type.Code == branchCode || (type.Id > 0 && branchIds?.Contains(type.Id) == true));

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
                List<Location> places = await LocationsRepository.GetWarehousesAsync(place?.Id ?? 0);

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
                List<DocumentType> types = await new DocumentTypesRepository().GetChildsAsync(type.Code, DocumentTypeFieldMasks.Tree);
                List<TreeDocumentType> items = types.Select(TreeDocumentType.From).ToList();

                // Типы этого списка — для создания и открытия документов (с базовым типом представлений)
                _documentTypes.Clear();
                _documentTypes.AddRange(types.Select(t => t.Clone()));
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
