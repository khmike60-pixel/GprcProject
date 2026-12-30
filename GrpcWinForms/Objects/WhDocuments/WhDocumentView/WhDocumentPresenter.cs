using Google.Protobuf.WellKnownTypes;
using GrpcCommonNet.Library.Common;
using GrpcWinForms.Objects.WhDocuments.Models;
using GrpcWinForms.Objects.WhDocuments.Repositories;
using GrpcWinForms.Objects.WhDocuments.WhDocumentView.Repositories;
using GrpcWinForms.Objects.WhDocuments.WhDocumentView.Controls;
using GrpcWinForms.Models;
using GrpcWinForms.Objects.Statuses.Sources;
using GrpcWinForms.Objects.Statuses.Views;
using GrpcWinForms.Objects.WhStock.Models;

namespace GrpcWinForms.Objects.WhDocuments.WhDocumentView
{
    /// <summary>
    /// Общая логика формы складского документа.
    /// Шапка: OK / Отмена / Применить доступны, только когда шапка отличается от сохранённой.
    ///   OK сохраняет и закрывает форму, «Применить» сохраняет без закрытия.
    ///   Новый документ по OK создаётся, форма остаётся открытой — после этого можно добавлять строки.
    /// Строки: каждое добавление, изменение и удаление сразу сохраняется на сервере (только у созданного
    ///   документа в статусе DRAFT). Шапка при этом не сохраняется.
    /// Об изменениях сообщает WhDocumentEventService (формы списков переизображают строку).
    /// </summary>
    public class WhDocumentPresenter
    {
        private readonly IWhDocumentEditView view;

        /// <summary>Идёт сохранение: повторное нажатие OK игнорируется.</summary>
        private bool saving;

        /// <summary>Пользователь выбрал склад в дереве (иначе склад документа не меняется).</summary>
        private bool placeFromChanged;
        private bool placeToChanged;

        /// <summary>Форма заполнена: изменения полей до этого момента не считаются правкой пользователя.</summary>
        private bool loaded;

        /// <summary>Шапка в том виде, в каком она сохранена (для доступности OK / Отмена / Применить).</summary>
        private HeaderState? savedHeader;

        private sealed record HeaderState(string Number, DateTime? Date, DateTime? Operation,
            int SenderId, int RecipientId, int LocationFromId, int LocationToId,
            DateTime? ReserveFrom, DateTime? ReserveTo, string Comment);

        public WhDocumentPresenter(IWhDocumentEditView view)
        {
            this.view = view ?? throw new ArgumentNullException(nameof(view));

            this.view.ViewLoaded += OnViewLoaded;
            this.view.OkClicked += async (s, e) => await SaveHeaderAsync(close: true);
            this.view.ApplyClicked += async (s, e) => await SaveHeaderAsync(close: false);
            this.view.CancelClicked += (s, e) => this.view.CloseWithResult(System.Windows.Forms.DialogResult.Cancel);
            this.view.HeaderChanged += (s, e) => UpdateButtons();
            this.view.StatusesClicked += OnStatusesClicked;
            this.view.RevertStatusClicked += OnRevertStatusClicked;
            if (this.view is ICreateShipmentView shipmentView)
                shipmentView.CreateShipmentClicked += OnCreateShipmentClicked;

            this.view.LinesGrid.AddRequested += async (s, e) =>
                await SaveLinesAsync(() => WhDocumentsRepository.AddLinesAsync(this.view.Document.Id, e.Lines), "добавлении строк");
            this.view.LinesGrid.LineEdited += async (s, e) =>
                await SaveLinesAsync(() => WhDocumentsRepository.UpdateLineAsync(e.Line, e.Fields), "изменении строки");
            this.view.LinesGrid.DeleteRequested += async (s, e) => await DeleteLinesAsync(e.Lines);
        }

        // async void обработчик: исключение закрыло бы приложение, поэтому перехватываем и показываем
        private async void OnViewLoaded(object? sender, EventArgs e)
        {
            // Статус могут изменить из другой формы (бронь снимается при исполнении отгрузки)
            if (view is System.Windows.Forms.Form form)
            {
                WhDocumentEventService.Instance.WhDocumentChanged += OnWhDocumentChanged;
                form.FormClosed += (s, a) => WhDocumentEventService.Instance.WhDocumentChanged -= OnWhDocumentChanged;
            }

            Utils.SetBusy(true, view);
            try
            {
                await LoadAsync();
            }
            catch (Exception ex)
            {
                Utils.SetBusy(false, view);
                view.ShowMessage("Ошибка при загрузке документа: " + ex.Message, "Ошибка");
            }
            finally
            {
                Utils.SetBusy(false, view);
            }
        }

        private async Task LoadAsync()
        {
            WhDocument document = view.Document ??= new WhDocument();

            // Существующий документ читаем полностью (в строке списка нет строк документа и дат статусов)
            if (!view.IsNew && document.Id > 0)
            {
                view.Document = document = KeepTypeAndView(await WhDocumentsRepository.GetAsync(document.Id), document);
            }

            // Строки сохраняются сразу; добавлять их можно только у созданного документа в статусе DRAFT
            ShowLines(document.Lines);
            ApplyLinesAccess(document);

            // В форме ордера номер — как в списке ордеров: номер заявки + «_O» (шапку ордера не сохраняют)
            view.NumberText = (document.Number ?? string.Empty)
                + (document.View != null && !string.IsNullOrEmpty(document.Number) ? OrderNumberSuffix : string.Empty);
            view.DocumentDate = ToLocal(document.Date) ?? (view.IsNew ? DateTime.Today : null);
            if (view is IActualDateView actualView)
            {
                view.OperationDate = ActualDateOf(document);
                actualView.ActualDateReadOnly = !CanEditActualDate(document);
            }
            else
            {
                view.OperationDate = ToLocal(document.DatePlan) ?? (view.IsNew ? DateTime.Now : null);
            }
            view.Sender = document.ContragentFrom;
            view.Recipient = document.ContragentTo;

            if (view is ICommentView commentView)
            {
                commentView.Comment = document.Comment ?? string.Empty;
                commentView.CommentReadOnly = !view.IsNew && !IsDraft(document);
            }

            // Период брони (формы брони): у новой заявки — с сегодняшнего дня
            if (view is IReserveDatesView reserve)
            {
                reserve.ReserveDateFrom = ToLocal(document.ReserveDateFrom)?.Date ?? (view.IsNew ? DateTime.Today : null);
                reserve.ReserveDateTo = ToLocal(document.ReserveDateTo)?.Date;
            }

            // Кто «своя организация»: в расходных документах — отправитель, в приходных (поступление) — получатель
            string code = (document.View ?? document.Type)?.Code ?? string.Empty;
            bool incoming = code is "Request_Input" or "Order_Input";
            if (incoming)
            {
                view.CddSender.GetDataSourceFuncAsync = WhDocumentRepository.LoadCompany;
                view.CddRecipient.GetDataSourceFuncAsync = WhDocumentRepository.LoadOurCompany;
            }
            else
            {
                view.CddSender.GetDataSourceFuncAsync = WhDocumentRepository.LoadOurCompany;
                view.CddRecipient.GetDataSourceFuncAsync = WhDocumentRepository.LoadCompany;
            }

            bool hasPlaceFrom = false;
            bool hasPlaceTo = false;

            // По коду представления (ордер) или типа документа (подтипы наследуют код родителя)
            switch ((document.View ?? document.Type)?.Code)
            {
                case "Request_Shipment":
                    // Заявка на отгрузку: склад отгрузки (откуда) нужен, склад поступления (куда) не нужен.
                    hasPlaceFrom = true; hasPlaceTo = false;
                    break;
                case "Request_Input":
                    // Заявка на поступление: склад отгрузки (откуда) не нужен, склад поступления (куда) нужен.
                    hasPlaceFrom = false; hasPlaceTo = true;
                    break;
                case "Request_Reserve":
                    // Заявка на бронирование: склад отгрузки (откуда) нужен, склад поступления (куда) не нужен.
                    hasPlaceFrom = true; hasPlaceTo = false;
                    break;
                case "Order_Output":
                    // Ордер на отгрузку: склад отгрузки (откуда) нужен, склад поступления (куда) не нужен.
                    hasPlaceFrom = true; hasPlaceTo = false;
                    break;
                case "Order_Input":
                    // Ордер на поступление: склад отгрузки (откуда) не нужен, склад поступления (куда) нужен.
                    hasPlaceFrom = false; hasPlaceTo = true;
                    break;
                case "Order_Reserve":
                    // Ордер на бронь: товар бронируется на складе отгрузки (откуда), склад поступления (куда) не нужен.
                    hasPlaceFrom = true; hasPlaceTo = false;
                    break;
                case "Order_WriteOff":
                    // Списание по акту инвентаризации: склад списания (откуда) нужен, склад поступления (куда) не нужен.
                    hasPlaceFrom = true; hasPlaceTo = false;
                    break;
                case "Order_Surplus":
                    // Оприходование по акту инвентаризации: склад отгрузки (откуда) не нужен, склад оприходования (куда) нужен.
                    hasPlaceFrom = false; hasPlaceTo = true;
                    break;
                case "Order_TransferOut":
                case "Order_TransferIn":
                    // Перемещение (отгрузка на другой склад и прием с другого склада): нужны оба склада.
                    hasPlaceFrom = true; hasPlaceTo = true;
                    break;
                case "Inventory_Act":
                    // Акт инвентаризации: инвентаризируемый склад — в поле «откуда» (на форме «Склад:»).
                    hasPlaceFrom = true; hasPlaceTo = false;
                    break;

            }

            // Заполняем склад / место хранения отгрузки (откуда).
            if (hasPlaceFrom)
            {
                // Ограничение для пользователя: можно выбироать только из дерева, ограниченного данным Id
                List<TreePlace> itemsFrom = await WhDocumentRepository.GetPlaces(new Location() { Id = 401 });

                view.TbPlaceFrom.BuildTree(itemsFrom);
                TreePlace treeItemFrom = new TreePlace() { Id = 77, ParentId = 401, Name = "Кичик Бешагач 86(Центральный офис)" }; // Текущее значение
                view.TbPlaceFrom.InitialNode = treeItemFrom;
            }
            else
            {
                // Склад отправителя не нужен (приходные документы): единственный выбор — «Из вне»
                TreePlace treeItemFrom = new TreePlace() { Id = -1, Name = "Из вне" };
                view.TbPlaceFrom.BuildTree(new List<TreePlace> { treeItemFrom });
                view.TbPlaceFrom.InitialNode = treeItemFrom;
            }

            // Заполняем склад / место хранения поступления (куда).
            if (hasPlaceTo)
            {
                List<TreePlace> itemsTo = await WhDocumentRepository.GetPlaces(new Location() { Id = 77 }); // Текущее значение
                view.TbPlaceTo.BuildTree(itemsTo);
                TreePlace treeItemTo = new TreePlace() { Id = 77, ParentId = 401, Name = "Кичик Бешагач 86(Центральный офис)" }; 
                view.TbPlaceTo.InitialNode = treeItemTo;
            }
            else
            {
                // Склад получателя не нужен (расходные документы): единственный выбор — «Во вне»
                TreePlace treeItemTo = new TreePlace() { Id = -1, Name = "Во вне" };
                view.TbPlaceTo.BuildTree(new List<TreePlace> { treeItemTo });
                view.TbPlaceTo.InitialNode = treeItemTo;
            }

            // У сохранённого документа показываем его склады, а не значения по умолчанию
            if (IsSet(document.LocationFrom)) view.TbPlaceFrom.InitialNode = ToTreePlace(document.LocationFrom);
            if (IsSet(document.LocationTo)) view.TbPlaceTo.InitialNode = ToTreePlace(document.LocationTo);

            // Подписываемся после установки начальных значений: учитывается только выбор пользователя.
            // Смена склада — изменение шапки: доступность OK / Применить пересчитывается сразу.
            view.TbPlaceFrom.TreeView.SelectionChanged += (s, e) => { placeFromChanged = true; UpdateButtons(); };
            view.TbPlaceTo.TreeView.SelectionChanged += (s, e) => { placeToChanged = true; UpdateButtons(); };

            view.ApplyVisible = !view.IsNew;
            view.StatusesEnabled = !view.IsNew && document.Id > 0;
            savedHeader = CaptureHeader();
            loaded = true;
            UpdateButtons();
            await ShowStatusAsync(document);
        }

        #region Фактическая дата (ордера на отгрузку и на поступление)

        /// <summary>
        /// Фактическая дата документа. Не указана: у исполненного — дата статуса (этой датой проведены
        /// операции), до исполнения — пусто.
        /// </summary>
        private static DateTime? ActualDateOf(WhDocument document) =>
            ToLocal(document.DateFact) ?? (document.Status?.Code == "EXECUTED" ? ToLocal(document.StatusDate) : null);

        private static bool CanEditActualDate(WhDocument document) =>
            document.Id > 0 && document.Status?.Code is "CONFIRMED" or "INPROCESS";

        /// <summary>Показывает фактическую дату после смены статуса; прочие поля шапки не трогает.</summary>
        private void ShowActualDate(WhDocument document)
        {
            if (view is not IActualDateView actualView) return;
            view.OperationDate = ActualDateOf(document);
            actualView.ActualDateReadOnly = !CanEditActualDate(document);
            if (savedHeader != null) savedHeader = savedHeader with { Operation = view.OperationDate };
            UpdateButtons();
        }

        /// <summary>В форме указана фактическая дата, которая ещё не сохранена.</summary>
        private bool ActualDateChanged =>
            view is IActualDateView && loaded && savedHeader != null && CanEditActualDate(view.Document)
            && view.OperationDate != savedHeader.Operation;

        /// <summary>
        /// Сохраняет фактическую дату: в ордере это единственное изменяемое поле шапки. false — не сохранена.
        /// </summary>
        private async Task<bool> SaveActualDateAsync()
        {
            if (saving) return false;
            saving = true;
            view.SaveEnabled = false;
            Utils.SetBusy(true, view);
            try
            {
                WhDocument document = view.Document.Clone();
                document.DateFact = ToTimestamp(view.OperationDate);
                WhDocument saved = await WhDocumentsRepository.SaveAsync(document, WhDocumentsRepository.DateFactMask);

                WhDocumentEventService.Instance.RaiseWhDocumentChanged(saved, WhDocumentChangeType.Updated);
                view.Document = KeepTypeAndView(saved, document);
                ShowActualDate(view.Document);
                return true;
            }
            catch (Exception ex)
            {
                Utils.SetBusy(false, view);
                view.ShowMessage("Ошибка при сохранении фактической даты: " + ex.Message, "Сохранение документа");
                return false;
            }
            finally
            {
                saving = false;
                Utils.SetBusy(false, view);
                UpdateButtons();
            }
        }

        #endregion

        /// <summary>
        /// Текущий статус — в тексте кнопки статуса, как в форме контракта. В форме ордера наименование
        /// берётся у представления (документ читается с наименованием статуса своего типа).
        /// </summary>
        private async Task ShowStatusAsync(WhDocument document)
        {
            bool isSaved = !view.IsNew && document.Id > 0;
            string name = isSaved ? document.Status?.Name ?? string.Empty : string.Empty;
            if (isSaved && document.View != null)
            {
                try
                {
                    DocumentStatusInfo info = await WhDocumentsRepository.GetStatusAsync(document.Id, document.View.Id);
                    if (!string.IsNullOrWhiteSpace(info.Current?.Name)) name = info.Current.Name;
                }
                catch (Exception)
                {
                    // не удалось прочитать — остаётся наименование статуса типа
                }
            }

            const string hint = "Изменить статус документа";
            view.ShowStatus(
                string.IsNullOrWhiteSpace(name) ? hint : $"Статус: {name}",
                isSaved && document.StatusDate != null
                    ? $"Статус с {ToLocal(document.StatusDate):dd.MM.yyyy HH:mm}. {hint}"
                    : hint);

            if (view is ICreateShipmentView shipmentView)
                shipmentView.CreateShipmentEnabled = isSaved && document.View == null && document.Status?.Code == "EXECUTED";
        }

        /// <summary>Статус этого документа изменён в другой форме: обновляются статус и доступ, шапка не трогается.</summary>
        private async void OnWhDocumentChanged(object? sender, WhDocumentChangedEventArgs e)
        {
            WhDocument? changed = e.Document;
            if (!loaded || saving || view.IsNew || changed == null || e.ChangeType == WhDocumentChangeType.Deleted
                || changed.Id != view.Document.Id || changed.Status == null
                || changed.Status.Id == view.Document.Status?.Id)
                return;

            try
            {
                view.Document.Status = changed.Status.Clone();
                view.Document.StatusDate = changed.StatusDate;
                view.Document.DateFact = changed.DateFact;
                ShowActualDate(view.Document);
                ApplyLinesAccess(view.Document);
                if (view is ICommentView commentView)
                    commentView.CommentReadOnly = !IsDraft(view.Document);
                await ShowStatusAsync(view.Document);
            }
            catch (Exception ex)
            {
                view.ShowMessage("Ошибка при обновлении статуса: " + ex.Message, "Статусы документа");
            }
        }

        private bool creatingShipment;

        /// <summary>«Создать отгрузку»: черновик заявки на отгрузку по этой брони; открывается его форма.</summary>
        private async void OnCreateShipmentClicked(object? sender, EventArgs e)
        {
            if (creatingShipment || view.IsNew || view.Document.Id <= 0) return;

            creatingShipment = true;
            Utils.SetBusy(true, view);
            try
            {
                WhDocument shipment = await WhDocumentsRepository.CreateShipmentAsync(view.Document.Id);
                WhDocumentEventService.Instance.RaiseWhDocumentChanged(shipment, WhDocumentChangeType.Created);
                if (view is System.Windows.Forms.Form { IsDisposed: false } owner)
                    WhDocumentFormFactory.Open(owner, shipment, isNew: false);
            }
            catch (Exception ex)
            {
                Utils.SetBusy(false, view);
                if (view is System.Windows.Forms.Form { IsDisposed: true }) return;
                view.ShowMessage(ex.Message, "Создать отгрузку");
            }
            finally
            {
                creatingShipment = false;
                Utils.SetBusy(false, view);
            }
        }

        /// <summary>
        /// «Откатить статус»: откат последнего перехода (Doc_RevertStatus). Связанные документы той же
        /// операции откатываются или удаляются на сервере; список получает события Updated / Deleted.
        /// </summary>
        private async void OnRevertStatusClicked(object? sender, EventArgs e)
        {
            WhDocument document = view.Document;
            if (view.IsNew || document == null || document.Id <= 0) return;

            var owner = view as System.Windows.Forms.IWin32Window;
            string question = $"Откатить последний переход статуса? Сейчас документ в статусе «{document.Status?.Name}».";
            if (System.Windows.Forms.MessageBox.Show(owner, question, "Откатить статус",
                    System.Windows.Forms.MessageBoxButtons.YesNo, System.Windows.Forms.MessageBoxIcon.Question)
                != System.Windows.Forms.DialogResult.Yes)
                return;

            Utils.SetBusy(true, view);
            try
            {
                var result = await WhDocumentsRepository.RevertStatusAsync(document.Id, document.Status?.Id ?? 0);
                WhStockEventService.Instance.RaiseWhStockChanged(document.Id);     // откат мог вернуть товар или бронь

                WhDocument loaded = KeepTypeAndView(await WhDocumentsRepository.GetAsync(document.Id), document);
                view.Document = loaded;
                ShowLines(loaded.Lines);
                ApplyLinesAccess(loaded);
                if (view is ICommentView commentView)
                    commentView.CommentReadOnly = !IsDraft(loaded);
                ShowActualDate(loaded);
                await ShowStatusAsync(loaded);

                WhDocumentEventService.Instance.RaiseWhDocumentChanged(loaded, WhDocumentChangeType.Updated);
                foreach (int id in result.UpdatedIds.Where(id => id != document.Id).Distinct())
                    WhDocumentEventService.Instance.RaiseWhDocumentChanged(
                        await WhDocumentsRepository.GetAsync(id), WhDocumentChangeType.Updated);
                foreach (int id in result.DeletedIds.Distinct())
                    WhDocumentEventService.Instance.RaiseWhDocumentChanged(new WhDocument { Id = id }, WhDocumentChangeType.Deleted);
            }
            catch (Exception ex)
            {
                Utils.SetBusy(false, view);
                view.ShowMessage("Откатить статус нельзя: " + ex.Message, "Откатить статус");
            }
            finally
            {
                Utils.SetBusy(false, view);
            }
        }

        /// <summary>
        /// Форма статусов. После записи документ перечитывается: от статуса зависит,
        /// можно ли править строки. Список переизобразит документ по событию из WhDocumentStatusSource.
        /// </summary>
        private async void OnStatusesClicked(object? sender, EventArgs e)
        {
            WhDocument document = view.Document;
            if (view.IsNew || document == null || document.Id <= 0) return;

            // Указанную, но не сохранённую фактическую дату сохраняем до смены статуса: ею проводятся операции
            if (ActualDateChanged)
            {
                if (!await SaveActualDateAsync()) return;
                document = view.Document;
            }

            try
            {
                // Переходы — представления формы: в форме заявки — заявки, в форме ордера — ордера
                if (!SetStatusForm.Edit(view as System.Windows.Forms.IWin32Window,
                        new WhDocumentStatusSource(document, document.View?.Id ?? 0)))
                    return;

                Utils.SetBusy(true, view);
                try
                {
                    WhDocument loaded = KeepTypeAndView(await WhDocumentsRepository.GetAsync(document.Id), document);
                    view.Document = loaded;
                    ShowLines(loaded.Lines);
                    ApplyLinesAccess(loaded);
                    if (view is ICommentView commentView)
                        commentView.CommentReadOnly = !IsDraft(loaded);
                    ShowActualDate(loaded);
                    await ShowStatusAsync(loaded);
                }
                finally
                {
                    Utils.SetBusy(false, view);
                }
            }
            catch (Exception ex)
            {
                view.ShowMessage("Ошибка при обновлении документа: " + ex.Message, "Статусы документа");
            }
        }

        /// <summary>
        /// Доступ к строкам: правятся только в черновике и не в форме ордера; место хранения
        /// (колонка по виду ордера) — и после подтверждения, до исполнения. Места склада для выбора
        /// загружаются в фоне.
        /// </summary>
        private void ApplyLinesAccess(WhDocument document)
        {
            view.LinesGrid.ReadOnly = !CanEditLines(document);

            LinePlaceMode mode = PlaceModeOf(document);
            int warehouseId = mode switch
            {
                LinePlaceMode.From => document.LocationFrom?.Id ?? 0,
                LinePlaceMode.To => document.LocationTo?.Id ?? 0,
                _ => 0
            };
            view.LinesGrid.PlaceMode = mode;
            view.LinesGrid.PlacesEditable = mode != LinePlaceMode.None && warehouseId > 0
                && !view.IsNew && document.Id > 0 && IsBeforeExecution(document);

            if (mode != LinePlaceMode.None) LoadPlaces(warehouseId);
        }

        /// <summary>
        /// Место в строках: отбора — в ордерах отгрузки, списания и отгрузки на другой склад,
        /// приёмки — в ордерах приёма, оприходования и приёма с другого склада; в заявках, брони и акте — нет.
        /// </summary>
        private static LinePlaceMode PlaceModeOf(WhDocument document) =>
            (document.View ?? document.Type)?.Code switch
            {
                "Order_Output" or "Order_WriteOff" or "Order_TransferOut" => LinePlaceMode.From,
                "Order_Input" or "Order_Surplus" or "Order_TransferIn" => LinePlaceMode.To,
                _ => LinePlaceMode.None
            };

        /// <summary>До исполнения: черновик, подтверждён, исполняется.</summary>
        private static bool IsBeforeExecution(WhDocument document) =>
            IsDraft(document) || document.Status.Code is "CONFIRMED" or "INPROCESS";

        private int placesWarehouseId = -1;      // склад, места которого уже загружены в грид

        /// <summary>Места хранения склада для колонки места (в фоне; ошибка — пустой список и сообщение).</summary>
        private async void LoadPlaces(int warehouseId)
        {
            if (warehouseId == placesWarehouseId) return;
            placesWarehouseId = warehouseId;
            if (warehouseId <= 0)
            {
                view.LinesGrid.SetPlaces(null);
                return;
            }
            try
            {
                List<Location> list = await GrpcWinForms.Objects.Locations.Repositories.LocationsRepository.ListAsync(
                    LocationType.LocationStorage, null, warehouseId);
                if (placesWarehouseId != warehouseId) return;       // уже нужен другой склад
                view.LinesGrid.SetPlaces(list);
            }
            catch (Exception ex)
            {
                placesWarehouseId = -1;
                view.ShowMessage("Ошибка при получении мест хранения: " + ex.Message, "Строки документа");
            }
        }

        /// <summary>Строки правятся только в черновике и не в форме ордера.</summary>
        private bool CanEditLines(WhDocument document) =>
            !view.IsNew && document.Id > 0 && document.View == null && IsDraft(document);

        /// <summary>
        /// Показывает строки документа и сумму по документу (итог «Сумма с НДС») в блоке сумм формы.
        /// </summary>
        private void ShowLines(IEnumerable<WhDocumentLine> lines)
        {
            List<WhDocumentLine> list = lines?.ToList() ?? new List<WhDocumentLine>();
            view.LinesGrid.SetLines(list);
            if (view is IDocumentSumView sumView)
                sumView.DocumentSum = list.Sum(l => new WhDocumentLineRow(l).Sum);
        }

        /// <summary>Суффикс номера ордера (как на сервере в списке: WhDocumentRepository.OrderNumberSuffix).</summary>
        private const string OrderNumberSuffix = "_O";

        private static bool IsDraft(WhDocument document) =>
            string.IsNullOrEmpty(document.Status?.Code) || document.Status.Code == "DRAFT";

        /// <summary>
        /// Документ, перечитанный с сервера, приходит без представления и, возможно, без формы типа:
        /// берём их из документа формы, чтобы форма оставалась формой заявки или ордера.
        /// </summary>
        private static WhDocument KeepTypeAndView(WhDocument loaded, WhDocument current)
        {
            if (string.IsNullOrWhiteSpace(loaded.Type?.Form) && current.Type != null)
                loaded.Type = current.Type;
            if (loaded.View == null && current.View != null)
                loaded.View = current.View;
            return loaded;
        }

        #region Шапка: изменения и сохранение

        /// <summary>Шапка в форме сейчас (склады — так, как они будут сохранены).</summary>
        private HeaderState CaptureHeader() => new(
            (view.NumberText ?? string.Empty).Trim(),
            view.DocumentDate,
            view.OperationDate,
            view.CddSender.SelectedItem?.Id ?? 0,
            view.CddRecipient.SelectedItem?.Id ?? 0,
            SelectedLocation(view.TbPlaceFrom, placeFromChanged, view.Document.LocationFrom)?.Id ?? 0,
            SelectedLocation(view.TbPlaceTo, placeToChanged, view.Document.LocationTo)?.Id ?? 0,
            (view as IReserveDatesView)?.ReserveDateFrom,
            (view as IReserveDatesView)?.ReserveDateTo,
            ((view as ICommentView)?.Comment ?? string.Empty).Trim());

        /// <summary>OK / Отмена / Применить: у нового документа — всегда, у сохранённого — если шапка изменена.</summary>
        private void UpdateButtons()
        {
            if (!loaded) return;
            bool changed;
            try
            {
                changed = view.IsNew || !Equals(CaptureHeader(), savedHeader);
            }
            catch (Exception)
            {
                changed = true;          // не удалось сравнить — сохранение не блокируем
            }
            view.SaveEnabled = !saving && changed;
        }

        /// <summary>
        /// Сохраняет шапку (строки не трогает). Новый документ создаётся, и форма остаётся открытой
        /// для ввода строк; у сохранённого OK закрывает форму, «Применить» — нет.
        /// </summary>
        private async Task SaveHeaderAsync(bool close)
        {
            if (saving) return;

            if (view.DocumentDate == null)
            {
                view.ShowMessage("Укажите дату документа.", "Проверка данных");
                return;
            }

            // В ордере на отгрузку и на поступление до исполнения меняется только фактическая дата
            if (ActualDateChanged && savedHeader != null
                && Equals(CaptureHeader(), savedHeader with { Operation = view.OperationDate }))
            {
                if (await SaveActualDateAsync() && close)
                    view.CloseWithResult(System.Windows.Forms.DialogResult.OK);
                return;
            }

            // Вне черновика шапку менять нельзя (позже здесь будет только «Через кого» — ViaMask)
            if (!view.IsNew && view.Document.Id > 0 && !IsDraft(view.Document))
            {
                view.ShowMessage($"Документ в статусе «{view.Document.Status?.Name}»: шапку можно изменить только в черновике"
                    + (view is IActualDateView ? ", в ордере до исполнения — только фактическую дату." : "."),
                    "Сохранение документа");
                return;
            }

            if (view is IReserveDatesView reserveDates)
            {
                if (reserveDates.ReserveDateFrom == null || reserveDates.ReserveDateTo == null)
                {
                    view.ShowMessage("Укажите период брони: «Бронь с» и «по».", "Проверка данных");
                    return;
                }
                if (reserveDates.ReserveDateFrom > reserveDates.ReserveDateTo)
                {
                    view.ShowMessage("Дата начала брони позже даты окончания.", "Проверка данных");
                    return;
                }
            }

            WhDocument document = view.Document.Clone();
            document.Number = view.NumberText.Trim();
            document.Date = ToTimestamp(view.DocumentDate);
            document.DatePlan = ToTimestamp(view.OperationDate);
            document.ContragentFrom = IsSet(view.Sender) ? view.Sender : null;
            document.ContragentTo = IsSet(view.Recipient) ? view.Recipient : null;
            if (view is ICommentView comment)
                document.Comment = (comment.Comment ?? string.Empty).Trim();
            if (view is IReserveDatesView reserveView)
            {
                document.ReserveDateFrom = ToTimestamp(reserveView.ReserveDateFrom);
                document.ReserveDateTo = ToTimestamp(reserveView.ReserveDateTo);
            }
            document.LocationFrom = SelectedLocation(view.TbPlaceFrom, placeFromChanged, view.Document.LocationFrom);
            document.LocationTo = SelectedLocation(view.TbPlaceTo, placeToChanged, view.Document.LocationTo);

            bool isNew = view.IsNew || document.Id == 0;
            if (isNew) document.Lines.Clear();

            saving = true;
            view.SaveEnabled = false;
            try
            {
                // Сервер возвращает документ, перечитанный из БД
                WhDocument saved;
                Utils.SetBusy(true, view);
                try
                {
                    saved = await WhDocumentsRepository.SaveAsync(document);
                }
                finally
                {
                    Utils.SetBusy(false, view);
                }

                WhDocumentEventService.Instance.RaiseWhDocumentChanged(
                    saved, isNew ? WhDocumentChangeType.Created : WhDocumentChangeType.Updated);

                view.Document = saved = KeepTypeAndView(saved, document);
                view.IsNew = false;

                if (close && !isNew)
                {
                    view.CloseWithResult(System.Windows.Forms.DialogResult.OK);
                    return;
                }

                // Форма остаётся открытой: документ создан или изменения применены
                if (isNew) view.Text = view.Text.Replace(" (новый)", string.Empty);
                view.ApplyVisible = true;
                view.StatusesEnabled = true;
                ShowLines(saved.Lines);
                ApplyLinesAccess(saved);
                savedHeader = CaptureHeader();
                await ShowStatusAsync(saved);
            }
            catch (Exception ex)
            {
                view.ShowMessage("Ошибка при сохранении документа: " + ex.Message, "Сохранение документа");
            }
            finally
            {
                saving = false;
                UpdateButtons();
            }
        }

        #endregion

        #region Строки: сохраняются сразу

        /// <summary>Добавление или изменение строк на сервере; затем показываются строки из БД.</summary>
        private async Task SaveLinesAsync(Func<Task<WhDocument>> call, string action)
        {
            if (view.Document.Id <= 0) return;

            Utils.SetBusy(true, view);
            try
            {
                ShowSavedLines(await call());
            }
            catch (Exception ex)
            {
                Utils.SetBusy(false, view);
                view.ShowMessage($"Ошибка при {action}: " + ex.Message, "Строки документа");
                ShowLines(view.Document.Lines);         // вернуть строки, как они сохранены
            }
            finally
            {
                Utils.SetBusy(false, view);
            }
        }

        private async Task DeleteLinesAsync(IReadOnlyList<WhDocumentLine> lines)
        {
            if (view.Document.Id <= 0 || lines.Count == 0) return;

            Utils.SetBusy(true, view);
            try
            {
                var (document, undeleted) = await WhDocumentsRepository.DeleteLinesAsync(view.Document.Id, lines.Select(l => l.Id));
                ShowSavedLines(document);

                if (undeleted.Count > 0)
                {
                    Utils.SetBusy(false, view);
                    var text = undeleted.Select(u =>
                    {
                        WhDocumentLine? line = lines.FirstOrDefault(l => l.Id == u.Id);
                        string name = line != null ? $"{line.Order}. {line.Name}" : $"Id {u.Id}";
                        return string.IsNullOrWhiteSpace(u.Reason) ? name : $"{name}: {u.Reason}";
                    });
                    view.ShowMessage("Не удалены строки:\n" + string.Join("\n", text), "Строки документа");
                }
            }
            catch (Exception ex)
            {
                Utils.SetBusy(false, view);
                view.ShowMessage("Ошибка при удалении строк: " + ex.Message, "Строки документа");
                ShowLines(view.Document.Lines);
            }
            finally
            {
                Utils.SetBusy(false, view);
            }
        }

        /// <summary>
        /// Строки и итоги из БД. Шапка формы не трогается: в ней могут быть несохранённые изменения.
        /// Списки получают документ, как он сохранён.
        /// </summary>
        private void ShowSavedLines(WhDocument saved)
        {
            view.Document.Lines.Clear();
            view.Document.Lines.AddRange(saved.Lines.Select(l => l.Clone()));
            ShowLines(saved.Lines);
            WhDocumentEventService.Instance.RaiseWhDocumentChanged(saved, WhDocumentChangeType.Updated);
        }

        #endregion

        private static bool IsSet(Location? location) => location != null && location.Id > 0;

        private static TreePlace ToTreePlace(Location location) =>
            new TreePlace { Id = location.Id, ParentId = location.ParentId, Name = location.Name ?? string.Empty };

        /// <summary>
        /// Склад для сохранения. Пользователь выбрал узел — берём его; «Во вне» (-1) и корень «...» (0) — без места.
        /// Не выбирал: у нового документа — начальное значение дерева, у сохранённого — его прежний склад.
        /// </summary>
        private Location? SelectedLocation(GrpcWinForms.Controls.TreeBox.TreeBox box, bool changed, Location? current)
        {
            GrpcWinForms.Controls.TreeBox.ITreeBoxData? node;
            try
            {
                if (changed) node = box.SelectedNode;
                else if (!view.IsNew) return current;
                else node = box.InitialNode;
            }
            catch (Exception)
            {
                node = null;     // начальный узел не задан
            }

            if (node == null) return current;
            if (node.Id <= 0) return null;
            return new Location { Id = node.Id, Name = node.Name ?? string.Empty };
        }

        private static bool IsSet(Contragent? contragent) => contragent != null && contragent.Id > 0;

        private static DateTime? ToLocal(Timestamp? value) => value?.ToDateTime().ToLocalTime();

        private static Timestamp? ToTimestamp(DateTime? value) =>
            value == null ? null : Timestamp.FromDateTime(DateTime.SpecifyKind(value.Value, DateTimeKind.Local).ToUniversalTime());


    }
}
