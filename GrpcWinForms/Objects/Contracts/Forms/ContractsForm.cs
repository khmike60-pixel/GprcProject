using C1.Win.Command;
using C1.Win.FlexGrid;
using Google.Protobuf.WellKnownTypes;
using GrapeCity.Documents.Common;
using Grpc.Core;
using GrpcCommonNet.Library.Common;
using GrpcWinForms.Controls.PermissionManager;
using GrpcCommonNet.Library.Contract;
using GrpcCommonNet.Library.Contragent;
using GrpcCommonNet.Library.Currency;
using GrpcCommonNet.Proto.Utils;
using GrpcWinForms.Controls.CompanyDropDown;
using GrpcWinForms.Forms;
using GrpcWinForms.GrpcUtils;
using GrpcWinForms.Models;
using GrpcWinForms.Objects.Contracts.ContractViews;
using GrpcWinForms.Objects.Contracts.Models;
using GrpcWinForms.Objects.DocumentTypes.Views.Forms;
using GrpcWinForms.Properties;
using SmartLib;
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Data;
//using System.Diagnostics.Contracts;
using System.Drawing;
using System.Linq;
using System.Reflection;
using System.Text;
using System.Threading.Tasks;
using System.Windows.Forms;
using System.Xml;
using System.Xml.Linq;
using static C1.Util.Win.Win32;
using Line = GrpcCommonNet.Library.Contract.Line;

namespace GrpcWinForms.Objects.Contracts.Forms
{
    public partial class ContractsForm : Form
    {
        private static ContractServices.ContractServicesClient _service;
        //private Loader loaderContracts = new Loader();
        //private Loader loaderLines = new Loader();
        private BindingList<Contract> contracts;
        private BindingList<Line> lines;
        private int rowCurrentContract;

        public ContractsForm()
        {
            InitializeComponent();

            if (DesignMode) return;
            // В конструкторе не выполняем логику. Используем LicenseManager.UsageMode.
            if (LicenseManager.UsageMode == LicenseUsageMode.Designtime)
                return;


            //loaderContracts.Parent = smartGridContracts1;
            //loaderLines.Parent = smartGridLines1;

            companyBuyer.GetDataSourceFunc = CompanyFilterLoad;
            companySeller.GetDataSourceFunc = CompanyFilterLoad;

            // Подписываемся на событие изменения контракта
            ContractEventService.Instance.ContractChanged += OnContractChanged;

        }

        #region Права

        private const string SaleTypeCode = "ContractSale";      // ветка типов, из которой создаётся контракт

        /// <summary>Права на типы контрактов списка (ключ — код объекта «Doc.Тип»). Читаются вместе со списком.</summary>
        private IReadOnlyDictionary<string, int> typeRights = new Dictionary<string, int>();

        protected override string? RightCode => Rights.CodeOf("Contracts");

        protected override void ApplyRights(bool canEdit) => UpdateButtons();

        private bool CanEditType(string? typeCode) =>
            typeRights.TryGetValue(Rights.CodeOf(typeCode), out int right) && right >= Rights.Edit;

        /// <summary>Контракт в строке дерева; null — заголовок, итоги или пустая строка.</summary>
        private TreeContract? ContractAt(int row) =>
            row >= smartGridContracts1.Rows.Fixed && row < smartGridContracts1.Rows.Count && smartGridContracts1.Rows[row].IsNode
                ? smartGridContracts1.Rows[row].Node?.Key as TreeContract
                : null;

        /// <summary>
        /// Создание — по праву на контракты продажи, удаление — на тип текущего контракта. «Редактировать»
        /// доступна всегда: без права контракт открывается для просмотра.
        /// </summary>
        private void UpdateButtons()
        {
            toolStripButtonNew.Enabled = CanEditType(SaleTypeCode);
            toolStripButtonDelete.Enabled = CanEditType(ContractAt(smartGridContracts1.Row)?.TypeCode);
        }

        private async Task ReadTypeRightsAsync(IEnumerable<TreeContract> contracts)
        {
            typeRights = await Rights.GetAsync(contracts.Select(c => c.TypeCode).Append(SaleTypeCode)
                .Where(code => !string.IsNullOrEmpty(code)).Distinct().Select(code => Rights.CodeOf(code)));
            if (!IsDisposed) UpdateButtons();
        }

        #endregion


        #region Refresh списка контрактов и списка строк

        private async void RefreshContract(object sender, EventArgs e)
        {
            if (DesignMode) return;
            smartGridContracts1.Focus();

            //loaderContracts.ShowLoader();
            Utils.SetBusy(true, sender);
            try
            {
                ListContractsRequest request = new ListContractsRequest()
                {
                    StartDate = period1.Period.From.ToUniversalTime().ToTimestamp(),
                    EndDate = period1.Period.To.ToUniversalTime().ToTimestamp()
                };
                if (companySeller.SelectedItem.Id != 0)
                    request.Seller = new Contragent() { Id = companySeller.SelectedCompany.Id };
                if (companyBuyer.SelectedItem.Id != 0)
                    request.Buyer = new Contragent() { Id = companyBuyer.SelectedCompany.Id };
                request.WithAdd = chWithAdd.Checked;

                request.FieldMask = new Google.Protobuf.WellKnownTypes.FieldMask()
                {
                    Paths = {  "node_id", "parent_node_id", "tree_level", "node_type",
                        "contract.id", "contract.root_id",
                        "contract.seller", "contract.buyer",
                        "contract.number", "contract.date", "contract.expiration_date", "contract.currency",
                        "contract.department", "contract.sum", "contract.type_contract",
                        "contract.status", "contract.status_date", "doc_name"
                    }
                };
                // Вызов через обёртку, которая сама обрабатывает RpcException(Unathenticated) и повторную авторизацию
                TreeNodeResponse response = await GrpcRetry.CallAsync(() =>
                   GrpcClients.GrpcClients.Contract.GetTreeContractsAsync(request).ResponseAsync
               );

                List<TreeContract> treeContracts = new List<TreeContract>();
                foreach (NodeContract node in response.NodeContracts)
                {
                    TreeContract treeContract = new TreeContract();
                    treeContract = treeContract.FromNodeContract(node);

                    if (!string.IsNullOrEmpty(node.Contract.DocName))
                        treeContract.Name = node.Contract.DocName + " " + node.Contract.Number;
                    treeContracts.Add(treeContract);
                }
                await ReadTypeRightsAsync(treeContracts);       // до показа: от прав зависят кнопки
                if (IsDisposed) return;
                smartGridContracts1.BuildTree(treeContracts, false);
                foreach (Node node in smartGridContracts1.Nodes)
                    node.Collapsed = true;

                //smartGridContracts1.Row = 0;
                smartGridContracts1.Row = smartGridContracts1.Rows.Fixed;
                UpdateButtons();
                RefreshLines(sender, e);

            }
            catch (Exception ex)
            {
                //loaderContracts.HideLoader();
                Utils.SetBusy(false, sender);
                MessageBox.Show(ex.Message, "Ошибка", MessageBoxButtons.OK, MessageBoxIcon.Error);
            }
            //loaderContracts.HideLoader();
            Utils.SetBusy(false, sender);
            return;

        }

        private async void RefreshLines(object sender, EventArgs e)
        {
            if (DesignMode) return;

            try
            {
                if (!smartGridContracts1.Rows[smartGridContracts1.Row].IsNode) return;
                /*
                if (smartGridContracts1.Row < smartGridContracts1.Rows.Fixed) return;
                if (smartGridContracts1.Rows[smartGridContracts1.Row].Node == null)
                {
                    lines = new BindingList<Line>();
                    smartGridLines1.BindList(lines);
                    return;
                }
                */
                //loaderLines.ShowLoader();
                Utils.SetBusy(true, smartGridLines1);
                if (smartGridContracts1.Row >= smartGridContracts1.Rows.Fixed)
                {
                    TreeContract _obj = smartGridContracts1.Rows[smartGridContracts1.Row].Node.Key as TreeContract;

                    ContractLineRequest request = new ContractLineRequest()
                    {
                        Id = _obj.ContractId,
                        All = false
                    };
                    ListContractLinesResponse response = await GrpcRetry.CallAsync(() =>
                        GrpcClients.GrpcClients.Contract.GetListContractLinesAsync(request).ResponseAsync);

                    lines = new BindingList<Line>(response.Lines);
                }
                smartGridLines1.BindList(lines);
                //loaderLines.HideLoader();
                Utils.SetBusy(false, smartGridLines1);

            }
            catch (Exception ex)
            {
                //loaderLines.HideLoader();
                Utils.SetBusy(false, smartGridLines1);
                MessageBox.Show(ex.Message, "Ошибка", MessageBoxButtons.OK, MessageBoxIcon.Error);
                return;

            }
        }

        private void ContractsForm_Load(object sender, EventArgs e)
        {
            if (DesignMode) return;
            try
            {
                smartGridLines1.ZeroVisibleColumns = new[] { "colVatPrc" };       // НДС 0 % — значимая ставка
                // С начала прошлого года: иначе в январе список пуст
                period1.Period.From = new DateTime(DateTime.Now.Year - 1, 1, 1);
                period1.Period.To = new DateTime(DateTime.Now.Year + 1, 1, 1).AddSeconds(-1);

                RefreshContract(sender, e);

                smartGridContracts1.AddSeparator();
                smartGridContracts1.AddItemToContextMenu("Новый контракт",
                    Properties.Resources.icons8_документ_50, toolStripButtonNew_Click);
                smartGridContracts1.AddItemToContextMenu("Новое допсоглашение",
                    Properties.Resources.icons8_agreement_50, toolStripButtonNew_Click);

            }
            catch (RpcException ex)
            {
                MessageBox.Show("Ошибка gRPC. \n" + ex.Message);
            }
        }


        #endregion


        #region Обработка событий общих кнопок контракта

        private void ToolStripMenuItemNewContract_Click(object sender, EventArgs e)
        {
            // Добавить новый контракт
            toolStripButtonNew_Click(sender, e);
        }

        private void toolStripButtonNew_Click(object sender, EventArgs e)
        {
            if (!CanEditType(SaleTypeCode))             // пункты контекстного меню сюда попадают и без права
            {
                MessageBox.Show(this, "Нет права на создание контрактов.", Text, MessageBoxButtons.OK, MessageBoxIcon.Information);
                return;
            }
            using (DocumentTypesForm form = new DocumentTypesForm())
            {
                form.DialogMode = true;
                form.HeadCode = "ContractSale";

                if (form.ShowDialog() == DialogResult.OK)
                {
                    DocumentType documentType = form.DocumentType;
                    Contract _contract = new Contract()
                    {
                        Id = 0,
                        Number = "",
                        Date = DateTime.Now.ToUniversalTime().ToTimestamp(),
                        RootId = 0,
                        TypeContract = new DocumentType() { Id = documentType.Id, Code = documentType.Code, Form = documentType.Form, Name = documentType.Name },
                        Data = documentType.Data

                    };

                    ViewContract viewContract = new ViewContract(_contract);
                    viewContract.ViewMode = ViewMode.New;

                    viewContract.Show();
                }
            }

        }

        private void toolStripButtonEdit_Click(object sender, EventArgs e)
        {
            int row = smartGridContracts1.Row;

            TreeContract rowNode = ContractAt(row);
            if (rowNode == null) return;
            //Contract contract = smartGridContracts1.ItemAt<Contract>(row);

            // Запрет редактирования подписанного контракта вернётся с новой схемой статусов
            Contract _contract = new Contract()
            {
                Id = rowNode.ContractId,
                Number = rowNode.Number,
                Date = rowNode.Date.ToUniversalTime().ToTimestamp(),
                RootId = rowNode.Contract_RootId ?? 0,
                TypeContract = new DocumentType() { Id = rowNode.TypeId, Code = rowNode.TypeCode, Form = rowNode.TypeForm, Name = rowNode.Type }
            };

            ViewContract viewContract = new ViewContract(_contract, smartGridContracts1.Rows[smartGridContracts1.Row].Node.Children > 0);
            viewContract.ViewMode = CanEditType(rowNode.TypeCode) ? ViewMode.Edit : ViewMode.View;

            viewContract.Show();

        }

        private void toolStripButtonRefresh_Click(object sender, EventArgs e)
        {
           RefreshContract(sender, e);
        }

        private async void toolStripButtonDelete_Click(object sender, EventArgs e)
        {
            int row = smartGridContracts1.Row;
            List<int> rows = smartGridContracts1.SelectedRows.Count == 0 ? new List<int> { row } : smartGridContracts1.SelectedRows.ToList();
            if (rows.Any(r => ContractAt(r) == null)) return;
            if (rows.Any(r => !CanEditType(ContractAt(r)!.TypeCode)))
            {
                MessageBox.Show(this, rows.Count == 1 ? "Нет права на удаление этого контракта."
                    : "Среди отмеченных есть контракты, на удаление которых нет права.", Text, MessageBoxButtons.OK, MessageBoxIcon.Information);
                return;
            }
            try
            {
                List<int> ids = new List<int>();
                List<int> indexList = new List<int>();
                List<int> oldList = new List<int>();
                List<int> newMarked = new List<int>();

                DialogResult result;
                if (smartGridContracts1.SelectedRows.Count == 0)
                { // Удаляется одна запись
                    result = MessageBox.Show(string.Join(Environment.NewLine,
                        "Удалить данную строку данных?"), "Удаление", MessageBoxButtons.OKCancel);

                    int i = (smartGridContracts1.Rows[smartGridContracts1.Row].Node.Key as TreeContract).ContractId;
                    ids.Add(i);
                    indexList.Add(smartGridContracts1.Rows[smartGridContracts1.Row].Index);
                    oldList.Add(smartGridContracts1.Rows[smartGridContracts1.Row].Index);
                    newMarked.Add(smartGridContracts1.Rows[smartGridContracts1.Row].Index);
                }
                else
                {
                    result = MessageBox.Show(string.Join(Environment.NewLine,
                        $"Вы отметили {smartGridContracts1.SelectedRows.Count} строк.",
                        "Удалить отмеченные строки?"), "Удаление", MessageBoxButtons.OKCancel);

                    oldList.AddRange(smartGridContracts1.SelectedRows);
                    newMarked.AddRange(smartGridContracts1.SelectedRows);
                    foreach (var index in smartGridContracts1.SelectedRows)
                    {
                        int i = (smartGridContracts1.Rows[index].Node.Key as TreeContract).ContractId;
                        ids.Add(i);
                    }
                    indexList.AddRange(oldList);
                }

                if (result == DialogResult.OK)
                {
                    DeleteIdsContractRequest request = new DeleteIdsContractRequest();
                    request.Ids.AddRange(ids);

                    UndeletedIdsContractResponse response = new UndeletedIdsContractResponse();
                    response = await GrpcRetry.CallAsync(() =>
                        GrpcClients.GrpcClients.Contract.DeleteIdsContractAsync(request).ResponseAsync);

                    List<int> undelIds = new List<int>();
                    foreach (var item in response.UndeletedIds) undelIds.Add(Convert.ToInt32(item));

                    smartGridContracts1.BeginUpdate();

                    // Убираем и списка помеченных в гриде записей удаленные 
                    smartGridContracts1.SelectedRows.Sort();
                    if (undelIds.Count == 0) smartGridContracts1.SelectedRows.Clear();
                    for (int i = undelIds.Count - 1; i >= 0; i--)
                    {
                        int index = smartGridContracts1.SelectedRows.Find(x => !x.Equals(undelIds[i]));
                        smartGridContracts1.SelectedRows.Remove(index);
                    }

                    // Удаляем реально удаленные записи из данных
                    indexList.Sort();
                    for (int i = indexList.Count - 1; i >= 0; i--)
                    {
                        smartGridContracts1.Rows.Remove(indexList[i]);
                    }
                    smartGridContracts1.EndUpdate();
                    if (response.UndeletedIds.Count > 0)
                        MessageBox.Show("Данные, которые не удалось удалить остались выделенными.");
                    smartGridContracts1.Row = row;
                    RefreshLines(sender,  e);
                }
            }
            catch (Exception ex)
            {
                MessageBox.Show(String.Join(Environment.NewLine, "Ошибка при удалении: ",
                    ex.Message));
            }
        }

        private void ToolStripMenuItemNewAgreement_Click(object sender, EventArgs e)
        {
            // Добавить дополнительное соглашение
            toolStripButtonNew_Click(sender, e);
        }

        #endregion


        #region Методы грида Контрактов

        /// <summary>
        /// Метод не работает, так как работа идет с нодами. Метод заполнения вычисляемых полей грида
        /// </summary>
        /// <param name="sender"></param>
        /// <param name="e"></param>
        private void smartGridContracts_GetUnboundValue(object sender, C1.Win.FlexGrid.UnboundValueEventArgs e)
        {

        }

        private void smartGridContracts1_RowColChange(object sender, EventArgs e)
        {
            UpdateButtons();
            if (rowCurrentContract == smartGridContracts1.Row) return;
            if (smartGridContracts1.Row < smartGridContracts1.Rows.Fixed || !smartGridContracts1.Rows[smartGridContracts1.Row].IsNode) return;
            //if (rowCurrentContract == smartGridContracts1.Row) return;
            //else rowCurrentContract = smartGridContracts1.Row;
            rowCurrentContract = smartGridContracts1.Row;
            try
            {
                RefreshLines(sender,e);
            }
            catch (Exception ex)
            {
                MessageBox.Show(ex.Message, "Ошибка", MessageBoxButtons.OK, MessageBoxIcon.Error);
                return;

            }
        }

        private void smartGridContracts_DoubleClick(object sender, EventArgs e)
        {
            Point pt = smartGridContracts1.PointToClient(Control.MousePosition);
            HitTestInfo hit = smartGridContracts1.HitTest(pt);

            if (hit.Row + 1 > smartGridContracts1.Rows.Count - smartGridContracts1.Footers.Descriptions.Count) return;
            if (hit.Row < smartGridContracts1.Rows.Fixed) return;

            TreeContract rowNode = smartGridContracts1.Rows[smartGridContracts1.Row].Node.Key as TreeContract;

            Contract _contract = new Contract()
            {
                Id = rowNode.ContractId,
                Number = rowNode.Number,
                Date = rowNode.Date.ToUniversalTime().ToTimestamp(),
                RootId = rowNode.Contract_RootId ?? 0,
                TypeContract = new DocumentType() { Id = rowNode.TypeId, Code = rowNode.TypeCode, Form = rowNode.TypeForm, Name = rowNode.Type }
            };

            ViewContract viewContract = new ViewContract(_contract, smartGridContracts1.Rows[smartGridContracts1.Row].Node.Children > 0);
            viewContract.ViewMode = ViewMode.View;

            viewContract.Show();

        }


        #endregion


        #region Методы грида строк Контрактов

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
                        e.Value = line.Amount == null || line.Amount.Units == 0 ? "" : MyConvert.ToDecimal(line.Amount);
                        break;
                    }
                case "colVatPrc":
                    {
                        e.Value = line.VatPrc == null ? "" : MyConvert.ToDecimal(line.VatPrc);      // 0 % показывается
                        break;
                    }
                case "colSumVat":
                    {
                        e.Value = line.SumVat == null || line.SumVat.Units == 0 ? "" : MyConvert.ToDecimal(line.SumVat);
                        break;
                    }
                case "colSum":
                    {
                        e.Value = line.Sum == null || line.Sum.Units == 0 ? "" : MyConvert.ToDecimal(line.Sum);
                        break;
                    }
            }

        }

        #endregion


        #region Методы для работы с контролами зоны фильтрации companyDropDown (желательно избавиться)

        private BindingList<Company> CompanyFilterLoad(string filter)
        {
            SearchRequest searchRequest = new SearchRequest()
            {
                Search = filter,
                Paging = new Paging() { PageNumber = 1, PageSize = 10 }
            };

            searchRequest.FieldMask = new() { Paths = { "id", "name", "taxno" } };

            ListContragentResponse searchResponse = GrpcRetry.Call(() =>
                GrpcClients.GrpcClients.Contragent.SearchListContragent(searchRequest));

            BindingList<Company> _contragents = new BindingList<Company>();
            foreach (Contragent item in searchResponse.Contragents)
            {
                _contragents.Add(new Company()
                {
                    Id = item.Id,
                    Name = item.Name,
                    TaxNo = item.Taxno
                });
            }
            return _contragents;
        }

        #endregion


        #region Обработка внешнего события об изменении данных
        private void OnContractChanged(object sender, ContractChangedEventArgs e)
        {
            // Проверяем, что изменение относится к текущему списку
            // Используем Invoke для безопасного обновления UI из другого потока
            if (this.InvokeRequired)
            {
                this.Invoke(new Action(() => HandleContractChange(e)));
            }
            else
            {
                HandleContractChange(e);
            }
        }

        private void HandleContractChange(ContractChangedEventArgs e)
        {
            int row = 0;
            int currentRow = smartGridContracts1.Row;
            TreeContract newTreeContract = new TreeContract() { ContractId = e.Contract.Id };

            // Запускаем поиск нужного нода и его замену на новый объект TreeContract
            List<Node> foundNodes = new List<Node>();
            Node fNode = FindAndReplace(smartGridContracts1.Nodes, newTreeContract);
            if(fNode != null) foundNodes.Add(fNode);

            if (fNode.Nodes.Length > 0)
            {
                Node fNodeCh = FindAndReplace(fNode.Nodes, newTreeContract);
                foundNodes.Add(fNodeCh);
            }
            //List<Node> foundNodes = FindAndReplaces(smartGridContracts1.Nodes, newTreeContract);

            foreach (Node foundNode in foundNodes)
            {
                TreeContract newtreeContract = new TreeContract();

                switch (e.ChangeType)
                {
                    case ContractChangeType.Updated:
                        if (foundNode == null) return; // ?????? Если нод не найден
                        newtreeContract = foundNode.Key as TreeContract;
                        newtreeContract.Currency = e.Contract.Currency?.Abbrev;
                        newtreeContract.Date = e.Contract.Date.ToDateTime();
                        newtreeContract.ContractDate = e.Contract.Date.ToDateTime();
                        newtreeContract.DateExpiried = e.Contract.ExpirationDate?.ToDateTime();
                        newtreeContract.Number = e.Contract.Number;
                        newtreeContract.Seller = e.Contract.Seller?.Name;
                        newtreeContract.Buyer = e.Contract.Buyer?.Name;
                        newtreeContract.Sum = MyConvert.ToDecimal(e.Contract.Sum);
                        newtreeContract.State = TreeContract.StatusText(e.Contract.Status);

                        row = foundNode.Row.Index;
                        if (row == currentRow)
                        {
                            smartGridContracts1.Row = row;
                            RefreshLines(this, new EventArgs());
                        }
                        break;
                    case ContractChangeType.Created:
                        // Для нового контракта создаем новый нод

                        newtreeContract.Id = e.Contract.Id * 1000 + 1;
                        newtreeContract.ParentId = 0;
                        newtreeContract.Number = e.Contract.Number;
                        newtreeContract.Sum = MyConvert.ToDecimal(e.Contract.Sum);
                        newtreeContract.Buyer = e.Contract.Buyer?.Name;
                        newtreeContract.ContractDate = e.Contract.Date.ToDateTime();
                        newtreeContract.ContractId = e.Contract.Id;
                        newtreeContract.Contract_RootId = e.Contract.RootId;
                        newtreeContract.Currency = e.Contract.Currency?.Abbrev;
                        newtreeContract.Date = e.Contract.Date.ToDateTime();
                        newtreeContract.ContractDate = e.Contract.Date.ToDateTime();
                        newtreeContract.DateExpiried = e.Contract.ExpirationDate?.ToDateTime();
                        newtreeContract.Seller = e.Contract.Seller?.Name;
                        newtreeContract.State = TreeContract.StatusText(e.Contract.Status);
                        newtreeContract.Type = e.Contract.TypeContract?.Name;
                        newtreeContract.TypeCode = e.Contract.TypeContract?.Code;
                        newtreeContract.TypeForm = e.Contract.TypeContract?.Form;
                        newtreeContract.TypeId = e.Contract.TypeContract.Id;

                        row = smartGridContracts1.Row;
                        smartGridContracts1.Rows.InsertNode(row, 0);
                        smartGridContracts1.Rows[row].Node.Key = newtreeContract;
                        smartGridContracts1.Row -= 1;
                        RefreshLines(this, new EventArgs());
                        break;
                }

                // Обновляем данные
                smartGridContracts1.Rows[row]["State"] = newtreeContract.State;
                smartGridContracts1.Rows[row]["Date"] = newtreeContract.Date;
                smartGridContracts1.Rows[row]["Sum"] = newtreeContract.Sum;
                smartGridContracts1.Rows[row]["Currency"] = newtreeContract.Currency;
                smartGridContracts1.Rows[row]["Seller"] = newtreeContract.Seller;
                smartGridContracts1.Rows[row]["Buyer"] = newtreeContract.Buyer;
                smartGridContracts1.Rows[row]["Type"] = newtreeContract.Type;
                smartGridContracts1.Rows[row]["Paid"] = newtreeContract.Paid;
                smartGridContracts1.Rows[row]["Shipped"] = newtreeContract.Shipped;
                smartGridContracts1.Rows[row]["DateExpiried"] = newtreeContract.DateExpiried;

                // А рамочный контракт?
                smartGridContracts1.Rows[row].Node.Data = string.IsNullOrEmpty(e.Contract.DocName) ? "Контракт " + e.Contract.Number : e.Contract.DocName + " " + e.Contract.Number;
            }


        }


        // Не забываем отписаться от события при закрытии формы
        protected override void OnFormClosed(FormClosedEventArgs e)
        {
            ContractEventService.Instance.ContractChanged -= OnContractChanged;
            base.OnFormClosed(e);
        }

        #endregion


        #region Технические методы
        /// <summary>
        /// Не используется. Метод формирует Nodes[] с учетом первичного контракта и допсоглашений
        /// </summary>
        /// <param name="nodes"></param>
        public void ProcessNodes(Node[] nodes)
        {
            if (nodes == null) return;

            // Итерируем по копии списка, так как будем изменять его во время обхода
            var originalNodes = new List<Node>(nodes);

            foreach (var node in originalNodes)
            {
                if (node.Nodes != null && node.Nodes.Length > 0)
                {
                    // Вставляем в начало списка детей
                    var newNode = node.AddNode(NodeTypeEnum.LastChild, node.Data);

                    // Попытка получить модель из родительского узла (Key хранит модель, использованную BuildTree)
                    var model = node.Key;
                    if (model != null)
                    {
                        // Устанавливаем модель в новый узел и заполняем значения колонок через свойства модели
                        newNode.Key = model;
                        var props = model.GetType().GetProperties();
                        foreach (var prop in props)
                        {
                            try
                            {
                                // Проверяем существование колонки и записываем значение
                                if (smartGridContracts1?.Cols != null && smartGridContracts1.Cols[prop.Name] != null)
                                {
                                    newNode.Row[prop.Name] = prop.GetValue(model);
                                }
                            }
                            catch
                            {
                                // Игнорируем несопоставимые свойства
                            }
                        }
                        newNode.Data += " (первичный контракт)";

                    }


                    // Рекурсивно обрабатываем детей
                    ProcessNodes(node.Nodes);
                }
            }
        }


        // Рекурсивный метод для поиска и замены node
        private Node FindAndReplace(Node[] nodes, TreeContract target)
        {
            foreach (Node node in nodes)
            {
                // Проверяем текущий узел
                if (node.Key is TreeContract key && key.ContractId == target.ContractId)
                {
                    if (node.Children == 0)
                        return node;
                }

                // Рекурсивно проверяем дочерние узлы
                if (node.Nodes != null && node.Nodes.Length > 0)
                {
                    Node n = FindAndReplace(node.Nodes, target);
                    if (n != null) return n;
                }
            }
            return null;
        }

        // Не рекурсивный метод для поиска и замены ВСЕХ node в одной ветке
        private List<Node> FindAndReplaces(Node[] nodes, TreeContract target)
        {
            List<Node> nodesFound = new();

            foreach (Node node in nodes)
            {
                // Проверяем текущий узел
                if (node.Key is TreeContract key && key.ContractId == target.ContractId)
                {

                    if (node.Children == 0)
                    {
                        nodesFound.Add(node);
                        return nodesFound;
                    }
                    else
                    {
                        nodesFound.Add(node);
                        foreach (Node child in node.Nodes)
                        {
                            if (child.Key is TreeContract keyChild && keyChild.ContractId == target.ContractId)
                            {
                                nodesFound.Add(child);
                            }
                        }
                    }
                    return nodesFound;
                }
            }
            return null;
        }
        #endregion
    }

}
