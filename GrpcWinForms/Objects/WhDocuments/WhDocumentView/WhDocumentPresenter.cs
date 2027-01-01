using GrpcWinForms.Controls.PermissionManager;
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
using GrpcWinForms.Objects.WhStock.Repositories;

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

        /// <summary>
        /// Права пользователя на этот документ (по его складу и организации). Перечитываются при каждом
        /// чтении документа, смене статуса и перед сохранением шапки. До чтения — ничего нельзя.
        /// </summary>
        private DocumentRights rights = DocumentRights.None;

        /// <summary>Право создать отгрузку по этой брони (форма брони).</summary>
        private bool canCreateShipment;

        /// <summary>Пользователь выбрал склад в дереве (иначе склад документа не меняется).</summary>
        private bool placeFromChanged;
        private bool placeToChanged;

        /// <summary>Склад в документе этого вида обязателен.</summary>
        private bool needPlaceFrom;
        private bool needPlaceTo;

        /// <summary>Форма заполнена: изменения полей до этого момента не считаются правкой пользователя.</summary>
        private bool loaded;

        /// <summary>Шапка в том виде, в каком она сохранена (для доступности OK / Отмена / Применить).</summary>
        private HeaderState? savedHeader;

        /// <summary>Срок брони в новой заявке, дней; наибольший — как на сервере.</summary>
        private const int DefaultReserveDays = 5;
        private const int MaxReserveDays = 365;

        private sealed record HeaderState(string Number, DateTime? Date, DateTime? Operation,
            int SenderId, int RecipientId, int LocationFromId, int LocationToId,
            int ReserveDays, string Comment, int ViaId);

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

            this.view.LinesGrid.SelectionSource = StockSelectionOf;
            this.view.LinesGrid.AddRequested += async (s, e) =>
                await SaveLinesAsync(() => WhDocumentsRepository.AddLinesAsync(this.view.Document.Id, e.Lines), "добавлении строк");
            this.view.LinesGrid.LineEdited += async (s, e) =>
                await SaveLinesAsync(() => WhDocumentsRepository.UpdateLineAsync(e.Line, e.Fields), "изменении строки");
            this.view.LinesGrid.LinesEdited += async (s, e) =>
                await SaveLinesAsync(() => WhDocumentsRepository.UpdateLinesAsync(this.view.Document.Id, e.Lines, e.Fields), "массовом изменении строк");
            this.view.LinesGrid.DeleteRequested += async (s, e) => await DeleteLinesAsync(e.Lines);
            this.view.LinesGrid.RefreshRequested += async (s, e) => await RefreshLinesAsync();
        }

        /// <summary>Форму закрыли, пока шёл запрос: обращаться к её элементам уже нельзя.</summary>
        private bool Closed => view is System.Windows.Forms.Form { IsDisposed: true } or System.Windows.Forms.Form { Disposing: true };

        /// <summary>
        /// Сообщение от имени формы. Форма уже закрыта: сообщения о записи показываются без владельца
        /// (иначе пользователь не узнает, что данные не сохранены), о чтении (reading) — не показываются.
        /// </summary>
        private void ShowMessage(string text, string caption, bool reading = false)
        {
            if (!Closed) view.ShowMessage(text, caption);
            else if (!reading) System.Windows.Forms.MessageBox.Show(text, caption);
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

            view.RevertStatusEnabled = false;       // до чтения прав
            Utils.SetBusy(true, view);
            try
            {
                await LoadAsync();
            }
            catch (Exception ex)
            {
                Utils.SetBusy(false, view);
                ShowMessage("Ошибка при загрузке документа: " + ex.Message, "Ошибка", reading: true);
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
                if (Closed) return;
            }

            // У нового документа склад и организация ещё не выбраны: права — наибольшие, при записи проверяются снова
            await LoadRightsAsync(document);
            bool stockAllowed = await Rights.GetAsync(WhStockRepository.RightCode) >= Rights.View;
            if (Closed) return;
            view.LinesGrid.StockAllowed = stockAllowed;
            if (!(view.IsNew ? rights.CanEdit : rights.CanView))
            {
                Utils.SetBusy(false, view);
                ShowMessage(view.IsNew ? "Нет права создавать документы этого вида." : "Нет прав на просмотр этого документа.", "Нет доступа");
                view.CloseWithResult(System.Windows.Forms.DialogResult.Cancel);
                return;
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
            if (view is IViaContragentView viaView)
                viaView.ViaContragent = document.ViaContragent;

            if (view is ICommentView commentView)
            {
                commentView.Comment = document.Comment ?? string.Empty;
                commentView.CommentReadOnly = !CanEditDraft(document);
            }

            // Срок брони (формы брони); период ставит сервер при бронировании
            if (view is IReserveDatesView reserve)
                reserve.ReserveDays = view.IsNew && document.ReserveDays == 0 ? DefaultReserveDays : document.ReserveDays;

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

            needPlaceFrom = hasPlaceFrom;
            needPlaceTo = hasPlaceTo;

            // Свой склад — из доступных по правам на документы этого вида, другая сторона перемещения — любой.
            // Склада по умолчанию нет; у нового документа подставляется, только если доступен один
            string placeCode = (document.View ?? document.Type)?.Code ?? string.Empty;
            if (hasPlaceFrom)
            {
                List<TreePlace> itemsFrom = await WhDocumentRepository.GetWarehousesAsync(
                    placeCode == "Order_TransferIn" ? null : placeCode, document.LocationFrom);
                if (Closed) return;
                ShowWarehouses(view.TbPlaceFrom, itemsFrom, placeCode != "Order_TransferIn");
            }
            else
            {
                // Склад отправителя не нужен (приходные документы): единственный выбор — «Из вне»
                TreePlace treeItemFrom = new TreePlace() { Id = -1, Name = "Из вне" };
                view.TbPlaceFrom.BuildTree(new List<TreePlace> { treeItemFrom });
                view.TbPlaceFrom.InitialNode = treeItemFrom;
            }

            if (hasPlaceTo)
            {
                List<TreePlace> itemsTo = await WhDocumentRepository.GetWarehousesAsync(
                    placeCode == "Order_TransferOut" ? null : placeCode, document.LocationTo);
                if (Closed) return;
                ShowWarehouses(view.TbPlaceTo, itemsTo, placeCode != "Order_TransferOut");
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

        /// <summary>Список складов для выбора; единственный доступный свой склад у нового документа подставляется.</summary>
        private void ShowWarehouses(GrpcWinForms.Controls.TreeBox.TreeBox box, List<TreePlace> places, bool own)
        {
            TreePlace? only = view.IsNew && own && places.Count == 1 ? places[0] : null;
            box.Text = string.Empty;
            box.BuildTree(places);               // добавляет корень «...» — склад не выбран
            if (only != null) box.InitialNode = only;
        }

        /// <summary>Отбор при выборе товара: дата и склад сохранённого документа; для прихода и акта — весь каталог.</summary>
        private StockSelection StockSelectionOf()
        {
            WhDocument document = view.Document;
            string code = (document.View ?? document.Type)?.Code ?? string.Empty;
            bool incoming = code is "Request_Input" or "Order_Input" or "Order_Surplus" or "Order_TransferIn";
            return new StockSelection(
                ToLocal(document.Date)?.Date ?? DateTime.Today,
                (incoming ? document.LocationTo : document.LocationFrom)?.Id ?? 0,
                OnlyPresent: !incoming && code != "Inventory_Act");
        }

        #region Права

        private async Task LoadRightsAsync(WhDocument document)
        {
            rights = await Rights.OfDocumentAsync(document);
            canCreateShipment = view is ICreateShipmentView && !view.IsNew && document.View == null
                && (await Rights.OfDocumentAsync(document, "Request_Shipment")).CanEdit;
        }

        /// <summary>Шапку можно править: новый документ или черновик, и есть право.</summary>
        private bool CanEditDraft(WhDocument document) => rights.CanEdit && (view.IsNew || IsDraft(document));

        #endregion

        #region Фактическая дата (ордера на отгрузку и на поступление)

        /// <summary>
        /// Фактическая дата документа. Не указана: у исполненного — дата статуса (этой датой проведены
        /// операции), до исполнения — пусто.
        /// </summary>
        private static DateTime? ActualDateOf(WhDocument document) =>
            ToLocal(document.DateFact) ?? (document.Status?.Code == "EXECUTED" ? ToLocal(document.StatusDate) : null);

        private bool CanEditActualDate(WhDocument document) =>
            rights.CanEdit && document.Id > 0 && document.Status?.Code is "CONFIRMED" or "INPROCESS";

        /// <summary>Показывает фактическую дату после смены статуса; прочие поля шапки не трогает.</summary>
        private void ShowActualDate(WhDocument document)
        {
            if (Closed || view is not IActualDateView actualView) return;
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
                ShowMessage("Ошибка при сохранении фактической даты: " + ex.Message, "Сохранение документа");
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

        #region «Через кого»

        /// <summary>В черновике — вместе с шапкой, у подтверждённого документа — отдельно (кладовщик, перед исполнением).</summary>
        private bool CanEditVia(WhDocument document) =>
            rights.CanEdit && (view.IsNew || IsDraft(document) || document.Status.Code == "CONFIRMED");

        /// <summary>«Через кого» изменено у подтверждённого документа и ещё не сохранено.</summary>
        private bool ViaChanged =>
            view is IViaContragentView via && loaded && savedHeader != null && !view.IsNew
            && !IsDraft(view.Document) && CanEditVia(view.Document)
            && (via.ViaContragent?.Id ?? 0) != savedHeader.ViaId;

        /// <summary>Сохраняет «Через кого» подтверждённого документа. false — не сохранено.</summary>
        private async Task<bool> SaveViaAsync()
        {
            if (saving) return false;
            saving = true;
            view.SaveEnabled = false;
            Utils.SetBusy(true, view);
            try
            {
                WhDocument document = view.Document.Clone();
                document.ViaContragent = ((IViaContragentView)view).ViaContragent;
                int viaId = document.ViaContragent?.Id ?? 0;
                WhDocument saved = await WhDocumentsRepository.SaveAsync(document, WhDocumentsRepository.ViaMask);

                WhDocumentEventService.Instance.RaiseWhDocumentChanged(saved, WhDocumentChangeType.Updated);
                view.Document = KeepTypeAndView(saved, document);
                if (savedHeader != null) savedHeader = savedHeader with { ViaId = viaId };
                return true;
            }
            catch (Exception ex)
            {
                Utils.SetBusy(false, view);
                ShowMessage("Ошибка при сохранении «Через кого»: " + ex.Message, "Сохранение документа");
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
            if (Closed) return;
            if (view is IReserveDatesView reserveView)
                reserveView.ShowReservePeriod(ToLocal(document.ReserveDateFrom)?.Date, ToLocal(document.ReserveDateTo)?.Date);
            if (view is IViaContragentView viaView)
                viaView.ViaContragentReadOnly = !CanEditVia(document);

            bool isSaved = !view.IsNew && document.Id > 0;
            view.RevertStatusEnabled = isSaved && rights.Can(DocumentRights.Revert);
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

            if (Closed) return;

            const string hint = "Изменить статус документа";
            view.ShowStatus(
                string.IsNullOrWhiteSpace(name) ? hint : $"Статус: {name}",
                isSaved && document.StatusDate != null
                    ? $"Статус с {ToLocal(document.StatusDate):dd.MM.yyyy HH:mm}. {hint}"
                    : hint);

            if (view is ICreateShipmentView shipmentView)
                shipmentView.CreateShipmentEnabled = canCreateShipment && isSaved && document.View == null && document.Status?.Code == "EXECUTED";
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
                view.Document.ReserveDateFrom = changed.ReserveDateFrom;
                view.Document.ReserveDateTo = changed.ReserveDateTo;
                using (Utils.Busy(view))
                    await LoadRightsAsync(view.Document);
                if (Closed) return;
                ShowActualDate(view.Document);
                ApplyLinesAccess(view.Document);
                if (view is ICommentView commentView)
                    commentView.CommentReadOnly = !CanEditDraft(view.Document);
                await ShowStatusAsync(view.Document);
            }
            catch (Exception ex)
            {
                ShowMessage("Ошибка при обновлении статуса: " + ex.Message, "Статусы документа", reading: true);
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
                ShowMessage(ex.Message, "Создать отгрузку");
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
                await LoadRightsAsync(loaded);
                ShowLines(loaded.Lines);
                ApplyLinesAccess(loaded);
                if (!Closed && view is ICommentView commentView)
                    commentView.CommentReadOnly = !CanEditDraft(loaded);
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
                ShowMessage("Откатить статус нельзя: " + ex.Message, "Откатить статус");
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

            if (ViaChanged)
            {
                if (!await SaveViaAsync() || Closed) return;
                document = view.Document;
            }

            // Указанную, но не сохранённую фактическую дату сохраняем до смены статуса: ею проводятся операции
            if (ActualDateChanged)
            {
                if (!await SaveActualDateAsync() || Closed) return;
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
                    await LoadRightsAsync(loaded);
                    if (Closed) return;
                    ShowLines(loaded.Lines);
                    ApplyLinesAccess(loaded);
                    if (view is ICommentView commentView)
                        commentView.CommentReadOnly = !CanEditDraft(loaded);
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
                ShowMessage("Ошибка при обновлении документа: " + ex.Message, "Статусы документа", reading: true);
            }
        }

        /// <summary>
        /// Доступ к строкам: правятся только в черновике и не в форме ордера; место хранения
        /// (колонка по виду ордера) — и после подтверждения, до исполнения. Места склада для выбора
        /// загружаются в фоне.
        /// </summary>
        private void ApplyLinesAccess(WhDocument document)
        {
            if (Closed) return;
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
                && rights.CanEdit && !view.IsNew && document.Id > 0 && IsBeforeExecution(document);

            // Место приёмки обязательно: вместо пустого сервер ставит склад получателя
            if (mode != LinePlaceMode.None)
                LoadPlaces(warehouseId, mode == LinePlaceMode.To ? document.LocationTo : null);
        }

        /// <summary>Место в строках по виду документа (у ордера — по представлению).</summary>
        private static LinePlaceMode PlaceModeOf(WhDocument document) =>
            LinePlaceModes.Of((document.View ?? document.Type)?.Code);

        /// <summary>До исполнения: черновик, подтверждён, исполняется.</summary>
        private static bool IsBeforeExecution(WhDocument document) =>
            IsDraft(document) || document.Status.Code is "CONFIRMED" or "INPROCESS";

        private int placesWarehouseId = -1;      // склад, места которого уже загружены в грид

        /// <summary>Места хранения склада для колонки места (в фоне; ошибка — пустой список и сообщение).</summary>
        private async void LoadPlaces(int warehouseId, Location? required)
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
                if (Closed || placesWarehouseId != warehouseId) return;       // уже нужен другой склад
                view.LinesGrid.SetPlaces(list, required);
            }
            catch (Exception ex)
            {
                placesWarehouseId = -1;
                ShowMessage("Ошибка при получении мест хранения: " + ex.Message, "Строки документа", reading: true);
            }
        }

        /// <summary>Строки правятся только в черновике и не в форме ордера.</summary>
        private bool CanEditLines(WhDocument document) =>
            rights.CanEdit && !view.IsNew && document.Id > 0 && document.View == null && IsDraft(document);

        /// <summary>
        /// Показывает строки документа и сумму по документу (итог «Сумма с НДС») в блоке сумм формы.
        /// </summary>
        /// <param name="full">«Обновить»: показать список заново; иначе обновляются только изменившиеся строки.</param>
        private void ShowLines(IEnumerable<WhDocumentLine> lines, bool full = false)
        {
            if (Closed) return;
            List<WhDocumentLine> list = lines?.ToList() ?? new List<WhDocumentLine>();
            view.LinesGrid.SetLines(list, full);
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
            (view as IReserveDatesView)?.ReserveDays ?? 0,
            ((view as ICommentView)?.Comment ?? string.Empty).Trim(),
            (view as IViaContragentView)?.ViaContragent?.Id ?? 0);

        /// <summary>OK / Отмена / Применить: у нового документа — всегда, у сохранённого — если шапка изменена.</summary>
        private void UpdateButtons()
        {
            if (!loaded || Closed) return;
            bool changed;
            try
            {
                changed = view.IsNew || !Equals(CaptureHeader(), savedHeader);
            }
            catch (Exception)
            {
                changed = true;          // не удалось сравнить — сохранение не блокируем
            }
            view.SaveEnabled = !saving && changed && rights.CanEdit;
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
                ShowMessage("Укажите дату документа.", "Проверка данных");
                return;
            }

            // Вне черновика меняются только «Через кого» (у подтверждённого) и фактическая дата ордера (до исполнения)
            if ((ActualDateChanged || ViaChanged) && savedHeader != null)
            {
                HeaderState now = CaptureHeader();
                if (Equals(now, savedHeader with { Operation = ActualDateChanged ? now.Operation : savedHeader.Operation, ViaId = now.ViaId }))
                {
                    if (ViaChanged && !await SaveViaAsync()) return;
                    if (ActualDateChanged && !await SaveActualDateAsync()) return;
                    if (close && !Closed) view.CloseWithResult(System.Windows.Forms.DialogResult.OK);
                    return;
                }
            }

            // Остальную шапку вне черновика менять нельзя
            if (!view.IsNew && view.Document.Id > 0 && !IsDraft(view.Document))
            {
                ShowMessage($"Документ в статусе «{view.Document.Status?.Name}»: шапку можно изменить только в черновике"
                    + (view is IViaContragentView ? ", у подтверждённого документа — «Через кого»" : string.Empty)
                    + (view is IActualDateView ? ", в ордере до исполнения — фактическую дату." : "."),
                    "Сохранение документа");
                return;
            }

            if (view is IReserveDatesView { ReserveDays: < 1 or > MaxReserveDays })
            {
                ShowMessage($"Укажите срок брони: от 1 до {MaxReserveDays} дней.", "Проверка данных");
                return;
            }

            WhDocument document = view.Document.Clone();
            document.Number = view.NumberText.Trim();
            document.Date = ToTimestamp(view.DocumentDate);
            document.DatePlan = ToTimestamp(view.OperationDate);
            document.ContragentFrom = IsSet(view.Sender) ? view.Sender : null;
            document.ContragentTo = IsSet(view.Recipient) ? view.Recipient : null;
            if (view is IViaContragentView viaView)
                document.ViaContragent = viaView.ViaContragent;
            if (view is ICommentView comment)
                document.Comment = (comment.Comment ?? string.Empty).Trim();
            if (view is IReserveDatesView reserveView)
                document.ReserveDays = reserveView.ReserveDays;
            document.LocationFrom = SelectedLocation(view.TbPlaceFrom, placeFromChanged, view.Document.LocationFrom);
            document.LocationTo = SelectedLocation(view.TbPlaceTo, placeToChanged, view.Document.LocationTo);

            if ((needPlaceFrom && document.LocationFrom == null) || (needPlaceTo && document.LocationTo == null))
            {
                ShowMessage(needPlaceFrom && needPlaceTo ? "Укажите склад отправителя и склад получателя." : "Укажите склад.", "Проверка данных");
                return;
            }

            bool isNew = view.IsNew || document.Id == 0;
            if (isNew) document.Lines.Clear();

            saving = true;
            view.SaveEnabled = false;
            try
            {
                // Сервер возвращает документ, перечитанный из БД
                WhDocument saved;
                bool allowed;
                Utils.SetBusy(true, view);
                try
                {
                    // Склад или организация могли смениться: права — по тем, что записываются
                    allowed = (await Rights.OfDocumentAsync(document)).CanEdit;
                    saved = allowed ? await WhDocumentsRepository.SaveAsync(document) : document;
                }
                finally
                {
                    Utils.SetBusy(false, view);
                }
                if (!allowed)
                {
                    ShowMessage("Нет права редактировать документы этого вида для выбранных склада и организации.",
                        "Сохранение документа");
                    return;
                }

                WhDocumentEventService.Instance.RaiseWhDocumentChanged(
                    saved, isNew ? WhDocumentChangeType.Created : WhDocumentChangeType.Updated);

                view.Document = saved = KeepTypeAndView(saved, document);
                view.IsNew = false;
                if (Closed) return;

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
                savedHeader = CaptureHeader();
                using (Utils.Busy(view))
                    await LoadRightsAsync(saved);
                ApplyLinesAccess(saved);
                await ShowStatusAsync(saved);
            }
            catch (Exception ex)
            {
                ShowMessage("Ошибка при сохранении документа: " + ex.Message, "Сохранение документа");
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
                ShowMessage($"Ошибка при {action}: " + ex.Message, "Строки документа");
                ShowLines(view.Document.Lines);         // вернуть строки, как они сохранены
            }
            finally
            {
                Utils.SetBusy(false, view);
            }
        }

        /// <summary>«Обновить» над строками: строки перечитываются с сервера. Шапка формы не трогается.</summary>
        private async Task RefreshLinesAsync()
        {
            if (view.IsNew || view.Document.Id <= 0) return;

            Utils.SetBusy(true, view);
            try
            {
                WhDocument saved = await WhDocumentsRepository.GetAsync(view.Document.Id);
                view.Document.Lines.Clear();
                view.Document.Lines.AddRange(saved.Lines.Select(l => l.Clone()));
                ShowLines(saved.Lines, full: true);
            }
            catch (Exception ex)
            {
                Utils.SetBusy(false, view);
                ShowMessage("Ошибка при получении строк документа: " + ex.Message, "Строки документа", reading: true);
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
                    ShowMessage("Не удалены строки:\n" + string.Join("\n", text), "Строки документа");
                }
            }
            catch (Exception ex)
            {
                Utils.SetBusy(false, view);
                ShowMessage("Ошибка при удалении строк: " + ex.Message, "Строки документа");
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
