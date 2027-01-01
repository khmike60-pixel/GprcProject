using C1.Framework;
using C1.Win.FlexGrid;
using Google.Protobuf.WellKnownTypes;
using GrapeCity.Documents.Common;
using Grpc.Core;
using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.Contract;
using GrpcCommonNet.Proto.Utils;
using GrpcWinForms.Controls.PermissionManager;
using GrpcWinForms.GrpcUtils;
using GrpcWinForms.Models;
using GrpcWinForms.Objects.Contracts.ContractViews;
using GrpcWinForms.Objects.Contracts.ContractViews.Interfaces;
using GrpcWinForms.Objects.Contracts.ContractViews.Presenters;
using GrpcWinForms.Objects.Contracts.ContractViews.Repositories;
using GrpcWinForms.Objects.Contracts.Forms;
using GrpcWinForms.Objects.Contracts.Models;
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Data;
using System.Diagnostics.Contracts;
using System.Diagnostics.Eventing.Reader;
using System.Drawing;
using System.Dynamic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;
using System.Windows.Forms;
using static C1.Util.Win.Win32;
using Contract = GrpcCommonNet.Library.Contract.Contract;
using Line = GrpcCommonNet.Library.Contract.Line;
using Status = GrpcCommonNet.Library.Common.Status;

namespace GrpcWinForms.Objects.Contracts.ContractViews
{
    public partial class ContractSaleStandartForm : ContractFormClass
    {
        #region Свойства

        private Contract contract;
        private BindingList<Line> lines = new BindingList<Line>();
        private int currentRow = 0;
        private CellStyle cellStyleDeleted;
        private CellStyle baseStyle;
        private bool contractEdited = false;
        private ContractPresenter presenter;
        private DocumentRights documentRights = DocumentRights.None;     // права на тип контракта, читаются вместе с ним
        
        public Control.ControlCollection ControlCollection { get => this.Controls; }

        //public bool CurrentMode = false;

        public Contract Contract { get => contract; set => contract = value; }

        #endregion


        #region Конструкторы  и заполнение данных
        public ContractSaleStandartForm()
        {
            InitializeComponent();
        }

        public ContractSaleStandartForm(Contract _contract)
        {
            InitializeComponent();
            contract = _contract;
        }

        private async void RefreshContractFull()
        {
            IDisposable busy = Utils.Busy(this);
            try
            {
                // Установление стиля для изображения удаленных строк в гриде
                cellStyleDeleted = this.smartGridLines1.Styles.Add("Deleted");
                // Получаем базовый стиль
                baseStyle = smartGridLines1.Styles.Normal;
                // Получаем базовый шрифт
                var baseFont = smartGridLines1.Font;

                // Определяем базовые свойства
                cellStyleDeleted.BackColor = baseStyle.BackColor;
                cellStyleDeleted.ForeColor = baseStyle.ForeColor;
                cellStyleDeleted.Font = new Font(baseFont.FontFamily, baseFont.Size, baseFont.Style | FontStyle.Strikeout);
                // Apply custom style to row 

                if (contract == null) return;
                if (this.contract.Id == 0)
                {
                    // Новый контракт?
                }
                else
                {
                    GetContractRequest requestContract = new GetContractRequest
                    {
                        ContractId = this.contract.Id
                    };
                    ContractResponse responseContract = await GrpcRetry.CallAsync(() =>
                        GrpcClients.GrpcClients.Contract.GetContractFullAsync(requestContract).ResponseAsync
                    );
                    contract = responseContract.Contract;

                    //await presenter.RefreshAsync();
                }

                string? rightsError = null;
                try
                {
                    documentRights = await Rights.OfTypeAsync(contract.TypeContract?.Code ?? string.Empty);
                }
                catch (Exception ex)
                {
                    documentRights = DocumentRights.None;       // не прочитались — только просмотр
                    rightsError = ex.Message;
                }

                headContractControl.SetControls(contract);
                sumContractControl1.SetControls(contract);
                ShowStatus();

                if (contract.Initiator == null) contract.Initiator = new Manager { Name = "" };
                if (contract.Executor == null) contract.Executor = new Manager { Name = "" };
                managerControl1.SetControl(contract);

                var properties = contract?.Data;
                if (properties != null)
                {
                    var _root = properties.Fields;
                    if (_root.Count != 0)
                    {
                        var firstName = properties.Fields.Keys.First();

                        var root = properties.Fields[firstName];

                        DataNode nodes = MyConvert.ProtoConverter.ToNodeTree(properties, firstName);
                        propertiesControl1.SetTreeNodes(nodes);
                    }
                }

                // Без права на правку контрактов этого типа карточка — только просмотр
                if (!documentRights.CanEdit) ViewMode = ViewMode.View;

                if (ViewMode == ViewMode.View)
                {
                    headContractControl.ReadOnly = managerControl1.ReadOnly =
                    sumContractControl1.ReadOnly = true;
                    buttonOk.Enabled = false;
                    toolStripButtonEdit.Enabled = true;
                    toolStripButtonNewLine.Enabled = false;
                    toolStripButtonDoubleLine.Enabled = false;
                    toolStripButtonEditLine.Enabled = false;
                    toolStripButtonDeleteLine.Enabled = false;
                    //toolStripButtonState.Enabled = false;

                    toolStripButtonSetupSpecification.Enabled = false;
                    smartGridLines1.AllowEditing = false;

                }
                if (ViewMode == ViewMode.Edit)
                {
                    headContractControl.ReadOnly = managerControl1.ReadOnly =
                    sumContractControl1.ReadOnly = false;
                    buttonOk.Enabled = true;
                    toolStripButtonEdit.Enabled = false;
                    toolStripButtonNewLine.Enabled = true;
                    toolStripButtonDoubleLine.Enabled = true;
                    toolStripButtonEditLine.Enabled = true;
                    toolStripButtonDeleteLine.Enabled = true;
                    //toolStripButtonState.Enabled = true;

                    toolStripButtonSetupSpecification.Enabled = true;
                    smartGridLines1.AllowEditing = true;

                }
                if (ViewMode == ViewMode.New)
                {
                    headContractControl.ReadOnly = managerControl1.ReadOnly =
                    sumContractControl1.ReadOnly = false;
                    buttonOk.Enabled = true;
                    toolStripButtonEdit.Enabled = true;
                    toolStripButtonNewLine.Enabled = true;
                    toolStripButtonDoubleLine.Enabled = true;
                    toolStripButtonEditLine.Enabled = true;
                    toolStripButtonDeleteLine.Enabled = true;
                    //toolStripButtonState.Enabled = true;

                    toolStripButtonSetupSpecification.Enabled = true;
                    smartGridLines1.AllowEditing = true;
                }

                lines = new BindingList<Line>(contract.Lines);
                smartGridLines1.BindList(lines);

                if (rightsError != null)
                {
                    busy.Dispose();
                    MessageBox.Show(this, rightsError, Text, MessageBoxButtons.OK, MessageBoxIcon.Error);
                }
            }
            catch (Exception ex)
            {
                busy.Dispose();
                MessageBox.Show("Ошибка в дополнительных параметрах");
            }
            finally
            {
                busy.Dispose();
            }

        }

        #endregion


        #region  Работа с вкладками

        private async void RefreshDocuments()
        {

        }

        #endregion


        #region Методы формы и кнопки формы
        private void ContractStandartForm_Load(object sender, EventArgs e)
        {
            smartGridLines1.ZeroVisibleColumns = new[] { "colVatPrc" };           // НДС 0 % — значимая ставка
            // Правая кнопка → «Массовое изменение»; при просмотре контракта недоступно (AllowEditing)
            smartGridLines1.MassEditColumns = new[] { "colPrice", "colVatPrc" };
            smartGridLines1.MassEdit += smartGridLines1_MassEdit;
            RefreshContractFull();

        }

        private void buttonCancel_Click(object sender, EventArgs e)
        {
            if (contractEdited)
            {
                if (MessageBox.Show(String.Join(Environment.NewLine, "Основные данные документа были изменены.",
                    "Записать изменения?"), "", MessageBoxButtons.OKCancel) == DialogResult.OK)
                    buttonOk_Click(sender, e);
            }
            else Close();
        }

        private async void buttonOk_Click(object sender, EventArgs e)
        {
            try
            {
                Contract oldContract = contract;
                // Сделать отдельный метод по обновлению контракта !!!!!

                // Обновление данных контракта на основе данных из headContractControl
                // Получаем выбранного покупателя из headContractControl
                if (headContractControl.companyBuyer.SelectedItem.Id != 0)
                    contract.Buyer = headContractControl.companyBuyer.SelectedCompany;

                // Получаем выбранного продавца из headContractControl
                if (headContractControl.companySeller.SelectedItem.Id != 0)
                    contract.Seller = headContractControl.companySeller.SelectedCompany;

                //if (headContractControl.comboBoxCurrency.SelectedIndex != 0)
                //    contract.Currency = headContractControl.comboBoxCurrency.SelectedItem.Id;    // Получаем выбранную валюту из headContractControl

                // Получаем номер контракта из headContractControl
                contract.Number = headContractControl.textBoxNumber.Text;

                // Получаем дату контракта из headContractControl
                contract.Date = headContractControl.dateEditStart.Value == DBNull.Value ?
                    null :
                    Convert.ToDateTime(headContractControl.dateEditStart.Value).ToUniversalTime().ToTimestamp();

                // Получаем дату окончания контракта из headContractControl
                contract.ExpirationDate = headContractControl.dateEditStop.Value == DBNull.Value ?
                    null :
                    Convert.ToDateTime(headContractControl.dateEditStop.Value).ToUniversalTime().ToTimestamp();
                contract.Currency = new Currency()
                {
                    Id = headContractControl.smartBoxCurrency.SelectedId,
                    Abbrev = headContractControl.smartBoxCurrency.SelectedId == 0 ? "" : headContractControl.smartBoxCurrency.Text
                };

                // Получаем наименование контракта из headContractControl
                contract.DocName = headContractControl.tbDocName.Text;

                // Обновление данных контракта на основе данных из sumContractControl1

                // Обновление данных контракта на основе данных из propertiesControl1

                // Обновление данных контракта на основе данных из smartGridLines1

                // Обновление данных контракта на основе данных из managerControl
                contract.Initiator = new Manager
                {
                    Id = managerControl1.smartBoxInitiator.SelectedId,
                    Name = managerControl1.smartBoxInitiator.Text
                };
                contract.Executor = new Manager
                {
                    Id = managerControl1.smartBoxExecutor.SelectedId,
                    Name = managerControl1.smartBoxExecutor.Text
                };

                ContractRequest request = new ContractRequest()
                {
                    Contract = contract
                };


                ContractResponse response = new ContractResponse();
                if (ViewMode == ViewMode.Edit)  // Редактируем запись
                {
                    if (request.Contract.Audit == null) request.Contract.Audit = new GrpcCommonNet.Library.Common.AuditInfo();
                    request.Contract.Audit.UpdateBy = MainClass.User.UserSymbol;
                    request.Contract.Audit.UpdateAt = DateTime.Now.ToUniversalTime().ToTimestamp();
                    request.Contract.Audit.UpdateUserid = MainClass.User.Id;

                    response = await GrpcRetry.CallAsync(() =>
                        GrpcClients.GrpcClients.Contract.UpdateContractAsync(request).ResponseAsync
                    );
                }
                if (ViewMode == ViewMode.New)  // Создаем новый контракт
                {
                    if (request.Contract.Audit == null) request.Contract.Audit = new GrpcCommonNet.Library.Common.AuditInfo();
                    request.Contract.Audit.CreateBy = MainClass.User.UserSymbol;
                    request.Contract.Audit.CreateAt = DateTime.Now.ToUniversalTime().ToTimestamp();
                    request.Contract.Audit.CreateUserid = MainClass.User.Id;

                    response = await GrpcRetry.CallAsync(() =>
                        GrpcClients.GrpcClients.Contract.CreateContractAsync(request).ResponseAsync
                    );
                }


                if (response.Result.Status != Status.Ok)
                {
                    contract = oldContract;
                    throw new InvalidOperationException($"Ошибка обновления / создания контракта: {response.Result.Message}");
                }
                contract = response.Contract;

                // Уведомляем всех подписчиков об изменении
                if (ViewMode == ViewMode.Edit)
                    ContractEventService.Instance.RaiseContractChanged(contract, ContractChangeType.Updated);
                if (ViewMode == ViewMode.New)
                    ContractEventService.Instance.RaiseContractChanged(contract, ContractChangeType.Created);

            }
            catch (Exception ex)
            {
                MessageBox.Show(ex.Message);
            }
            Close();
        }

        private async void c1DockingTab2_SelectedIndexChanged(object sender, EventArgs e)
        {
            if (c1DockingTab2.SelectedIndex == 2)
            {
                RefreshDocuments();
            }
        }

        #endregion


        #region Методы smartGridLines

        private void smartGridLines1_OwnerDrawCell(object sender, C1.Win.FlexGrid.OwnerDrawCellEventArgs e)
        {
            int row = e.Row;
            Line line = smartGridLines1.ItemAt<Line>(row);

            if (!Validate(line))
            {
                // Добавляем Strikeout
                smartGridLines1.Rows[e.Row].Style = cellStyleDeleted;
            }
            else
            {
                // Убираем Strikeout, если он был
                smartGridLines1.Rows[e.Row].Style = baseStyle;
            }
        }

        private void smartGridLines1_BeforeEdit(object sender, RowColEventArgs e)
        {
            try
            {
                Line line = smartGridLines1.ItemAt<Line>(e.Row);

                // Получаем базовый шрифт
                var baseFont = smartGridLines1.Styles.Normal.Font ?? smartGridLines1.Font ?? SystemFonts.DefaultFont;

                if (!Validate(line))
                    smartGridLines1.Rows[e.Row].Style = cellStyleDeleted;
                else
                    // Убираем Strikeout, если он был
                    smartGridLines1.Rows[e.Row].Style = baseStyle;

                if (!Validate(line))
                {
                    smartGridLines1.Rows[e.Row].AllowEditing = false;
                    MessageBox.Show(string.Join(Environment.NewLine, "Нельзя редактировать удаленную строку"));
                }

            }
            catch (Exception ex)
            {
                MessageBox.Show(string.Join(Environment.NewLine, "Ошибка при смене стиля", ex.Message));
            }
        }

        private void smartGridLines_GetUnboundValue(object sender, C1.Win.FlexGrid.UnboundValueEventArgs e)
        {
            Line line = smartGridLines1.ItemAt<Line>(e.Row);
            if (line == null) return;
            switch (smartGridLines1.Cols[e.Col].Name)
            {
                case "colUnitShort":
                    {
                        e.Value = line.Unit == null ? "" : line.Unit.Short;
                        break;
                    }
                case "colQty":
                    {
                        e.Value = line.Qty == null || line.Qty.Units == 0 ? "" : MyConvert.ToDecimal(line.Qty);
                        break;
                    }
                case "colPrice":
                    {
                        e.Value = line.Price == null || line.Price.Units == 0 ? "" : MyConvert.ToDecimal(line.Price);
                        break;
                    }
                case "colAmount":
                    {
                        e.Value = line.Operation == "удалена" ? "" : MyConvert.ToDecimal(line.Amount);
                        break;
                    }
                case "colVatPrc":
                    {
                        e.Value = line.VatPrc == null ? "" : MyConvert.ToDecimal(line.VatPrc);      // 0 % показывается
                        break;
                    }
                case "colSumVat":
                    {
                        e.Value = line.Operation == "удалена" ? "" : MyConvert.ToDecimal(line.SumVat);
                        break;
                    }
                case "colSum":
                    {
                        e.Value = line.Operation == "удалена" ? "" : MyConvert.ToDecimal(line.Sum);
                        break;
                    }
            }
        }

        private void smartGridLines1_SetUnboundValue(object sender, UnboundValueEventArgs e)
        {
            try
            {
                Line line = smartGridLines1.ItemAt<Line>(e.Row);
                if (line == null) return;
                switch (smartGridLines1.Cols[e.Col].Name)
                {
                    case "colQty":
                        line.Qty = MyConvert.ToDecimalValue(Convert.ToDecimal(e.Value));
                        break;
                    case "colPrice":
                        line.Price = MyConvert.ToDecimalValue(Convert.ToDecimal(e.Value));
                        break;
                    case "colAmount":
                        line.Amount = MyConvert.ToDecimalValue(Convert.ToDecimal(e.Value));
                        break;
                    case "colVatPrc":
                        line.VatPrc = MyConvert.ToDecimalValue(Convert.ToDecimal(e.Value));
                        break;
                    case "colSumVat":
                        line.SumVat = MyConvert.ToDecimalValue(Convert.ToDecimal(e.Value));
                        break;
                    case "colSum":
                        line.Sum = MyConvert.ToDecimalValue(Convert.ToDecimal(e.Value));
                        break;
                }
            }
            catch (Exception ex)
            {
                MessageBox.Show(string.Join(Environment.NewLine, "Ошибка при редактировании.",
                    ex.Message));
            }
        }

        private async void smartGridLines1_AfterEdit(object sender, RowColEventArgs e)
        {
            int row = smartGridLines1.Row;

            Line line = smartGridLines1.ItemAt<Line>(e.Row);
            if (line == null) return;
            UpdateContractLineRequest request = new UpdateContractLineRequest()
            { Line = line, FieldMask = new FieldMask { Paths = { } } };
            IDisposable busy = Utils.Busy(this);
            try
            {

                switch (smartGridLines1.Cols[e.Col].Name)
                {
                    case "Order":
                        line.Order = Convert.ToInt32(smartGridLines1[e.Row, e.Col]);
                        request.FieldMask.Paths.Add("order");
                        break;
                    case "Name":
                        line.Name = smartGridLines1[e.Row, e.Col].ToString();
                        request.FieldMask.Paths.Add("name");
                        break;
                    case "colQty":
                        line.Qty = MyConvert.ToDecimalValue(smartGridLines1[e.Row, e.Col].ToString());
                        request.FieldMask.Paths.Add("qty");
                        break;
                    case "colPrice":
                        line.Price = MyConvert.ToDecimalValue(smartGridLines1[e.Row, e.Col].ToString());
                        request.FieldMask.Paths.Add("price");
                        break;
                    case "colAmount":
                        line.Amount = MyConvert.ToDecimalValue(smartGridLines1[e.Row, e.Col].ToString());
                        request.FieldMask.Paths.Add("amount");
                        break;
                    case "colVatPrc":
                        request.FieldMask.Paths.Add("vat_prc");
                        break;
                    case "colSumVat":
                        request.FieldMask.Paths.Add("sum_vat");
                        break;
                    case "colSum":
                        request.FieldMask.Paths.Add("sum");
                        break;
                }

                request.Line = line;

                //  Обновляем строку контракта на сервере   
                ContractLineResponse response = await GrpcRetry.CallAsync(() =>
                        GrpcClients.GrpcClients.Contract.UpdateContractLineAsync(request).ResponseAsync);

                if (response.Result.Status == Status.Ok)
                {
                    int index = SmartLib.SmartGrid.IndexOfItem(lines, line);     // при сортировке не равен номеру строки
                    if (index >= 0) lines[index] = response.Line;
                }

                await RefreshContractSumAsync();
            }
            catch (Exception ex)
            {
                busy.Dispose();
                MessageBox.Show(string.Join(Environment.NewLine, "Ошибка при редактировании.",
                    ex.Message));
            }
            finally
            {
                busy.Dispose();
            }
        }

        /// <summary>Перечитывает контракт после изменения строк: сумма в форме и уведомление подписчиков.</summary>
        private async Task RefreshContractSumAsync()
        {
            GetContractRequest contractRequest = new GetContractRequest() { ContractId = contract.Id };
            ContractResponse contractResponse = await GrpcRetry.CallAsync(() =>
                    GrpcClients.GrpcClients.Contract.GetContractAsync(contractRequest).ResponseAsync);
            if (contractResponse.Result.Status != Status.Ok) return;

            contract = contractResponse.Contract;
            sumContractControl1.textBoxSumContract.Value = MyConvert.ToDecimal(contract.Sum);

            // Уведомляем всех подписчиков об изменении контракта
            ContractEventService.Instance.RaiseContractChanged(contract, ContractChangeType.Updated);
            contractEdited = true;
        }

        /// <summary>
        /// Массовое изменение цены или % НДС в помеченных строках: все или ни одной.
        /// Удалённые строки не меняются; строки, где значение уже такое, не отправляются.
        /// </summary>
        private async void smartGridLines1_MassEdit(object sender, SmartLib.MassEditEventArgs e)
        {
            if (ViewMode == ViewMode.View) return;
            decimal value = decimal.TryParse(Convert.ToString(e.Value), out decimal v) ? v : 0m;
            string field = e.Column.Name == "colPrice" ? "price" : "vat_prc";

            List<Line> marked = e.Rows.Select(r => smartGridLines1.ItemAt<Line>(r)).Where(l => l != null).ToList();
            int skipped = marked.Count(l => !Validate(l));

            var changed = new List<Line>();
            foreach (Line line in marked.Where(Validate))
            {
                if (MyConvert.ToDecimal(field == "price" ? line.Price : line.VatPrc) == value) continue;
                Line copy = line.Clone();
                if (field == "price") copy.Price = MyConvert.ToDecimalValue(value);
                else copy.VatPrc = MyConvert.ToDecimalValue(value);
                changed.Add(copy);
            }

            IDisposable busy = Utils.Busy(this);
            try
            {
                if (changed.Count > 0)
                {
                    var request = new UpdateContractLinesRequest { ContractId = contract.Id, FieldMask = new FieldMask { Paths = { field } } };
                    request.Lines.AddRange(changed);
                    ListContractLinesResponse response = await GrpcRetry.CallAsync(() =>
                        GrpcClients.GrpcClients.Contract.UpdateContractLinesAsync(request).ResponseAsync);
                    if (response.Result.Status != Status.Ok)
                        throw new InvalidOperationException(response.Result.Message);

                    // Обновляются только изменённые строки
                    Dictionary<int, Line> saved = response.Lines.ToDictionary(l => l.Id);
                    smartGridLines1.ReplaceItems(lines, lines.Where(l => saved.ContainsKey(l.Id)).Select(l => (l, saved[l.Id])).ToList());
                    await RefreshContractSumAsync();
                }
                if (skipped > 0)
                {
                    busy.Dispose();
                    MessageBox.Show($"Удалённые строки не изменены: {skipped}.", "Массовое изменение");
                }
            }
            catch (Exception ex)
            {
                busy.Dispose();
                MessageBox.Show(string.Join(Environment.NewLine, "Ошибка при массовом изменении.", ex.Message), "Массовое изменение");
            }
            finally
            {
                busy.Dispose();
            }
        }

        private void smartGridLines1_DoubleClick(object sender, EventArgs e)
        {
            if (ViewMode == ViewMode.View) return;
            int row = smartGridLines1.Row;
            if (row < smartGridLines1.Rows.Fixed || row >= smartGridLines1.Rows.Count) return;
            Line line = smartGridLines1.ItemAt<Line>(row);


        }
        #endregion


        #region События верхних кнопок

        /// <summary>
        /// Статус контракта — общая форма статусов документов (SetStatusForm) через общие методы
        /// сервиса статусов. После перехода контракт перечитывается, список получает событие Updated.
        /// </summary>
        private async void toolStripButtonState_Click(object sender, EventArgs e)
        {
            if (contract == null || contract.Id <= 0)
            {
                MessageBox.Show("Сначала сохраните контракт.", "Статус документа", MessageBoxButtons.OK, MessageBoxIcon.Information);
                return;
            }

            string kind = string.IsNullOrWhiteSpace(contract.TypeContract?.Name) ? "Контракт" : contract.TypeContract.Name;
            string number = string.IsNullOrWhiteSpace(contract.Number) ? $"№ {contract.Id}" : contract.Number;
            string numberDate = contract.Date == null ? number : $"{number} от {contract.Date.ToDateTime().ToLocalTime():dd.MM.yyyy}";

            bool changed = Statuses.Views.SetStatusForm.Edit(this,
                new Statuses.Sources.DocumentStatusSource(contract.Id, kind, numberDate, typeCode: contract.TypeContract?.Code));
            if (changed) await ReloadStatusAsync("Статус документа");
        }

        /// <summary>
        /// «Откатить статус»: контракт возвращается в предыдущий статус (общая процедура Doc_RevertStatus).
        /// Из черновика откатывать нечего; нужно право на действие «Откатить статус».
        /// </summary>
        private async void toolStripButtonRevert_Click(object sender, EventArgs e)
        {
            if (contract == null || contract.Id <= 0 || contract.Status == null) return;

            const string caption = "Откатить статус";
            if (MessageBox.Show(this, $"Откатить последний переход статуса? Сейчас контракт в статусе «{contract.Status.Name}».",
                    caption, MessageBoxButtons.YesNo, MessageBoxIcon.Question) != DialogResult.Yes)
                return;

            string? error = null;
            using (Utils.Busy(this))
            {
                try
                {
                    await Statuses.Sources.DocumentStatusSource.RevertAsync(contract.Id, contract.Status.Id);
                }
                catch (Exception ex)
                {
                    error = ex.Message;
                }
            }
            if (IsDisposed) return;
            if (error != null)
                MessageBox.Show(this, "Откатить статус нельзя: " + error, caption, MessageBoxButtons.OK, MessageBoxIcon.Warning);
            else
                await ReloadStatusAsync(caption);
        }

        /// <summary>Перечитывает статус после перехода или отката; остальное в карточке не меняется. Список получает Updated.</summary>
        private async Task ReloadStatusAsync(string caption)
        {
            try
            {
                Utils.SetBusy(true, this);
                ContractResponse response = await GrpcRetry.CallAsync(() =>
                    GrpcClients.GrpcClients.Contract.GetContractFullAsync(new GetContractRequest { ContractId = contract.Id }).ResponseAsync);
                if (response.Result.Status == Status.Ok && response.Contract != null)
                {
                    contract.Status = response.Contract.Status;
                    contract.StatusDate = response.Contract.StatusDate;
                    ShowStatus();
                    ContractEventService.Instance.RaiseContractChanged(contract, ContractChangeType.Updated);
                }
            }
            catch (Exception ex)
            {
                Utils.SetBusy(false, this);
                MessageBox.Show("Ошибка при чтении контракта: " + ex.Message, caption);
            }
            finally
            {
                Utils.SetBusy(false, this);
            }
        }

        /// <summary>Текущий статус контракта — в тексте кнопки статуса; доступность отката — по статусу и праву.</summary>
        private void ShowStatus()
        {
            string name = contract?.Status?.Name;
            toolStripButtonState.Text = string.IsNullOrWhiteSpace(name) ? "Изменить статус документа" : $"Статус: {name}";
            toolStripButtonState.ToolTipText = contract?.StatusDate == null
                ? "Изменить статус документа"
                : $"Статус с {contract.StatusDate.ToDateTime().ToLocalTime():dd.MM.yyyy HH:mm}. Изменить статус документа";

            toolStripButtonRevert.Enabled = contract is { Id: > 0, Status: not null }
                && contract.Status.Code != "DRAFT" && documentRights.Can(DocumentRights.Revert);
        }

        private void toolStripButtonEdit_Click(object sender, EventArgs e)
        {

        }

        #endregion


        #region События нижних кнопок (строк контракта)

        /// <summary>
        /// Добавить новую строку контракта
        /// </summary>
        /// <param name="sender"></param>
        /// <param name="e"></param>
        private async void toolStripButtonNewLine_Click(object sender, EventArgs e)
        {
            IDisposable busy = Utils.Busy(this);
            try
            {
                CreateContractLineRequest request = new CreateContractLineRequest
                {
                    Line = new Line
                    {
                        ContractId = contract.Id,
                        PreviousId = null,
                        Product = null,
                        Unit = null,
                        //                    Order = 0,
                        Name = "Новая строка",
                        Qty = MyConvert.ToDecimalValue(1),
                        BasePrice = MyConvert.ToDecimalValue(0),
                        BaseDiscount = MyConvert.ToDecimalValue(0),
                        DiscountAdditional = MyConvert.ToDecimalValue(0),
                        Price = MyConvert.ToDecimalValue(0),
                        //                    Amount = MyConvert.ToDecimalValue(0),
                        IsVat = true,
                        VatPrc = MyConvert.ToDecimalValue(12),
                        //                    SumVat = MyConvert.ToDecimalValue(0),
                        //                    Sum = MyConvert.ToDecimalValue(0),
                        Comment = "",
                        RoundForLine = MyConvert.ToDecimalValue(0),
                        Specification = 1,
                        AddedFrom = "",
                        Audit = new GrpcCommonNet.Library.Common.AuditInfo
                        {
                            CreateUserid = 0,                                       // Должно заполнятся на службе
                            CreateBy = "",                                          // Должно заполнятся на службе
                            CreateAt = DateTime.Now.ToUniversalTime().ToTimestamp() // Должно заполнятся на службе 
                        },
                        Operation = "новая"
                    }
                };

                ContractLineResponse response = await GrpcRetry.Call(() =>
                    GrpcClients.GrpcClients.Contract.CreateContractLineAsync(request).ResponseAsync
                );

                if (response.Result.Status != Status.Ok)
                {
                    throw new InvalidOperationException($"Ошибка создания строки контракта: {response.Result.Message}");
                }

                smartGridLines1.InsertBeforeCurrent(lines, response.Line);
                contractEdited = true;
            }
            catch (Exception ex)
            {
                busy.Dispose();
                MessageBox.Show(String.Join(Environment.NewLine, "Ошибка при добавлении строки контракта",
                    ex.Message));
            }
            finally
            {
                busy.Dispose();
            }
        }

        /// <summary>
        /// Удалить строки контракта
        /// </summary>
        /// <param name="sender"></param>
        /// <param name="e"></param>
        private async void toolStripButtonDeleteLine_Click(object sender, EventArgs e)
        {
            int row = smartGridLines1.Row;
            if (row < smartGridLines1.Rows.Fixed || row >= smartGridLines1.Rows.Count) return;
            //Line line = smartGridLines1.ItemAt<Line>(row);

            List<int> selectedList = new List<int>();
            if (smartGridLines1.SelectedRows == null || smartGridLines1.SelectedRows.Count == 0)
                selectedList.Add(smartGridLines1.Row);
            else
                selectedList.AddRange(smartGridLines1.SelectedRows);

            List<int> canDelete = new List<int>();

            Dictionary<int, string> canUpdate = new Dictionary<int, string>();

            foreach (int index in selectedList)
            {
                Line line = smartGridLines1.ItemAt<Line>(index);
                if (line == null) continue;
                switch (line.Operation)
                {
                    case "новая":
                        {
                            // Просто можно удалить, так как она добавлена именно здесь
                            line.Operation = "удалена";
                            canDelete.Add(line.Id);      // Требуется удаление
                            break;
                        }
                    case "удалена":
                        {
                            // Восстанавливаем строку:
                            // Если PreviousId != null, то Operation = ""
                            // Если PreviousId == null, то Operation = "новая"
                            if (line.PreviousId != null)
                                line.Operation = "";
                            else
                                line.Operation = "новая";
                            canUpdate.Add(line.Id, line.Operation);
                            break;
                        }
                    case "изменена":
                        {
                            // Случай, когда строка "из предыдущего документа", но изменена в данном 
                            // Operation = "удалена"
                            line.Operation = "удалена";
                            canUpdate.Add(line.Id, line.Operation);
                            break;
                        }
                    case "":
                        {
                            // Случай, когда строка "из предыдущего документа", и в данном документе не менялась
                            // Operation = "удалена"
                            line.Operation = "удалена";
                            canUpdate.Add(line.Id, line.Operation);
                            break;
                        }
                    default:
                        {
                            // На всякий слуяай
                            return;
                        }
                }
            }

            // Удаление доступных к удалению строк
            DeleteIdsContractLineRequest requestDelete = new DeleteIdsContractLineRequest();
            requestDelete.Ids.AddRange(canDelete);

            UndeletedIdsContractLineResponse response;
            using (Utils.Busy(this))
                response = await GrpcRetry.Call(() =>
                    GrpcClients.GrpcClients.Contract.DeleteIdsContractLineAsync(requestDelete).ResponseAsync);
            contractEdited = true;

            // Удалённые на сервере строки убираются из грида; неудалённые снова «новые»
            if (response.Result?.Status == Status.Ok)
            {
                var undeleted = new HashSet<int>(response.UndeletedIds);
                smartGridLines1.RemoveItems(lines,
                    lines.Where(l => canDelete.Contains(l.Id) && !undeleted.Contains(l.Id)).ToList());
                foreach (Line line in lines.Where(l => undeleted.Contains(l.Id))) line.Operation = "новая";
            }

            /*   Необходимо массовое редактирование поля Operation
            
            UpdateContractLineRequest request = new UpdateContractLineRequest
            { Line = line, FieldMask = new FieldMask { Paths = { "operation" } } };
            
            try
            {
                ContractLineResponse response = await GrpcRetry.Call(() =>
                    GrpcClients.GrpcClients.Contract.UpdateContractLineAsync(request).ResponseAsync
                );
                if (response.Result.Status != Status.Ok)
                {
                    throw new InvalidOperationException($"Ошибка обновления строки контракта: {response.Result.Message}");
                }
                // Обновляем строку в BindingList
                int updatedRow = row - smartGridLines1.Rows.Fixed;
                lines[updatedRow] = response.Line;
            }
            catch (Exception ex)
            {
                MessageBox.Show(String.Join(Environment.NewLine, "Ошибка при удалении строки контракта",
                    ex.Message));
            }
            */
        }

        /// <summary>
        /// Настроить спецификации
        /// </summary>
        /// <param name="sender"></param>
        /// <param name="e"></param>
        private void toolStripButtonSetupSpecification_Click(object sender, EventArgs e)
        {
            using (var setupSpecificationForm = new SetupSpecificationForm())
            {
                if (setupSpecificationForm.ShowDialog() == DialogResult.OK)
                {
                    var str = setupSpecificationForm.StringJson;
                    // Handle OK result if needed
                }
            }
        }

        /// <summary>
        /// Обновить строки контракта
        /// </summary>
        /// <param name="sender"></param>
        /// <param name="e"></param>
        private void toolStripButtonRefreshLines_Click(object sender, EventArgs e)
        {
            RefreshContractFull();

        }


        /// <summary>
        /// Валидация строки. Пока реализована тольео смена стиля для удаленных записей
        /// </summary>
        /// <param name="line"></param>
        /// <returns></returns>
        private bool Validate(Line line)
        {
            if (line == null) return true;
            if (line.Operation == "удалена") return false;
            return true;
        }


        #endregion



    }
}
