using C1.Win.FlexGrid;
using GrpcCommonNet.Library.Common;
using GrpcWinForms.Models;
using GrpcWinForms.Objects.DocumentTypes.Models;
using GrpcWinForms.Objects.DocumentTypes.Presenters;
using GrpcWinForms.Objects.DocumentTypes.Views;

namespace GrpcWinForms.Objects.DocumentTypes.Views.Forms
{
    public partial class DocumentTypesForm : Form, IDocumentTypesView
    {
        private readonly DocumentTypesPresenter presenter;
        //private readonly Loader loader = new Loader();
        private DocumentType? selectedItem;

        public string HeadCode { get; set; } = string.Empty;
        public bool DialogMode { get; set; }
        public DocumentType? SelectedItem { get => selectedItem; set => selectedItem = value; }

        /// <summary>Выбранный тип в режиме выбора (DialogMode). Для вызывающих форм.</summary>
        public DocumentType DocumentType => selectedItem ?? new DocumentType();

        public event EventHandler? ViewLoaded;
        public event EventHandler? RefreshRequested;
        public event EventHandler? ItemDoubleClicked;
        public event EventHandler? CreateRequested;
        public event EventHandler? EditRequested;
        public event EventHandler? DeleteRequested;
        public event EventHandler? StatusesRequested;
        public event EventHandler? TransferRequested;
        public event EventHandler<DocumentTypeStateEventArgs>? StateRequested;
        public event EventHandler<DocumentTypeMovedEventArgs>? NodeMoved;

        public DocumentTypesForm()
        {
            InitializeComponent();
            //loader.Parent = gridDocumentTypes;
            //loader.Size = gridDocumentTypes.Size;

            presenter = new DocumentTypesPresenter(this);
        }

        #region Права

        public const string Right = "DocumentTypes";

        protected override string? RightCode => Right;

        /// <summary>«Редактировать» и «Статусы» остаются: без права и у проверенного или утверждённого типа они открываются для просмотра.</summary>
        protected override void ApplyRights(bool canEdit)
        {
            toolStripButtonNew.Enabled = canEdit;
            toolStripButtonDelete.Enabled = canEdit;
            // При выборе типа из документа — только выбор
            toolStripButtonTransfer.Enabled = canEdit && !DialogMode;
            toolStripButtonChecked.Enabled = CanCheck && !DialogMode;
            toolStripButtonApprove.Enabled = CanApprove && !DialogMode;
            gridDocumentTypes.AllowNodeMove = canEdit && !DialogMode;     // при выборе типа дерево не меняется
        }

        #endregion

        #region IDocumentTypesView

        public TreeDocumentType? CurrentItem => ItemAt(gridDocumentTypes.Row);

        public IList<TreeDocumentType> CheckedItems
        {
            get
            {
                var result = new List<TreeDocumentType>();
                if (gridDocumentTypes.SelectedRows == null) return result;

                foreach (int row in gridDocumentTypes.SelectedRows)
                {
                    TreeDocumentType? item = ItemAt(row);
                    if (item != null) result.Add(item);
                }
                return result;
            }
        }

        public void ShowLoading(bool loading)
        {
            //if (loading) loader.ShowLoader();
            //else loader.HideLoader();
        }

        public void ShowTree(IList<TreeDocumentType> items)
        {
            gridDocumentTypes.BeginUpdate();
            try
            {
                gridDocumentTypes.SelectedRows?.Clear();
                gridDocumentTypes.BuildTree(items.ToList());

                if (DialogMode)
                {
                    for (int i = 0; i < gridDocumentTypes.Cols.Count; i++)
                        gridDocumentTypes.Cols[i].Visible = false;
                    gridDocumentTypes.Cols[0].Visible = gridDocumentTypes.Cols["Name"].Visible = true;
                }

                // Коды видны в карточке; «Контракт» имеет смысл только в ветке контрактов
                gridDocumentTypes.Cols["Code"].Visible = gridDocumentTypes.Cols["Form"].Visible = false;
                if (!IsContractsBranch) gridDocumentTypes.Cols["IsContract"].Visible = false;
                ShowHeadName(items);

                ConfigureLevels(gridDocumentTypes.GetDepth());
            }
            finally
            {
                gridDocumentTypes.EndUpdate();
            }
        }

        /// <summary>Открыта ветка контрактов: показывается признак «это Контракт».</summary>
        private bool IsContractsBranch => HeadCode == "Contracts";

        private string? baseText;       // заголовок формы без наименования узла

        /// <summary>Наименование начального узла — в заголовке: формы из разных пунктов меню различаются.</summary>
        private void ShowHeadName(IEnumerable<TreeDocumentType> items)
        {
            baseText ??= Text;
            string? head = string.IsNullOrEmpty(HeadCode) ? null : items.FirstOrDefault(i => i.Code == HeadCode)?.Name;
            Text = string.IsNullOrEmpty(head) ? baseText : $"{baseText}: {head}";
        }

        public bool InsertChildOfCurrent(TreeDocumentType item)
        {
            int row = gridDocumentTypes.Row;
            if (ItemAt(row) == null) return false;

            Node parentNode = gridDocumentTypes.Rows[row].Node;
            Node newNode = parentNode.AddNode(NodeTypeEnum.FirstChild, item.Name);
            newNode.Key = item;

            gridDocumentTypes.Row = newNode.Row.Index;
            FillRow(newNode.Row.Index, item);
            return true;
        }

        public void ReplaceCurrent(TreeDocumentType item)
        {
            int row = gridDocumentTypes.Row;
            if (ItemAt(row) == null) return;

            gridDocumentTypes.Rows[row].Node.Key = item;
            FillRow(row, item);
        }

        public void ReplaceItems(IEnumerable<TreeDocumentType> items)
        {
            Dictionary<int, TreeDocumentType> byId = items.ToDictionary(i => i.Id);
            gridDocumentTypes.BeginUpdate();
            try
            {
                for (int row = gridDocumentTypes.Rows.Fixed; row < gridDocumentTypes.Rows.Count; row++)
                {
                    if (ItemAt(row) is not { } old || !byId.TryGetValue(old.Id, out TreeDocumentType? item)) continue;
                    gridDocumentTypes.Rows[row].Node.Key = item;
                    FillRow(row, item);
                }
            }
            finally
            {
                gridDocumentTypes.EndUpdate();
            }
        }

        public void UpdateMoved(TreeDocumentType item)
        {
            Node? node = gridDocumentTypes.Rows.Cast<Row>()
                .Where(r => r.IsNode)
                .Select(r => r.Node)
                .FirstOrDefault(n => n?.Key is TreeDocumentType t && t.Id == item.Id);
            if (node?.Key is not TreeDocumentType old) return;

            string oldNames = old.ParentNames ?? string.Empty;
            string oldIds = old.ParentIds ?? string.Empty;

            gridDocumentTypes.BeginUpdate();
            try
            {
                gridDocumentTypes.CheckChilds(node, n =>        // сам узел и все подчинённые
                {
                    if (n.Key is not TreeDocumentType type) return;

                    type.ParentNames = ReplacePrefix(type.ParentNames, oldNames, item.ParentNames);
                    type.ParentIds = ReplacePrefix(type.ParentIds, oldIds, item.ParentIds);
                    type.DocKind = item.DocKind;
                    gridDocumentTypes.Rows[n.Row.Index]["ParentNames"] = type.ParentNames;
                });
                old.ParentId = item.ParentId;
                old.Parent = item.Parent;
            }
            finally
            {
                gridDocumentTypes.EndUpdate();
            }
        }

        private static string ReplacePrefix(string? path, string oldPrefix, string newPrefix) =>
            path != null && path.StartsWith(oldPrefix, StringComparison.Ordinal)
                ? newPrefix + path[oldPrefix.Length..]
                : path ?? string.Empty;

        public void RemoveItems(IEnumerable<int> ids)
        {
            var idSet = new HashSet<int>(ids);
            if (idSet.Count == 0) return;

            gridDocumentTypes.BeginUpdate();
            try
            {
                var rowsToRemove = new List<Row>();
                foreach (Row r in gridDocumentTypes.Rows)
                {
                    if (r.IsNode && r.Node?.Key is TreeDocumentType item && idSet.Contains(item.Id))
                        rowsToRemove.Add(r);
                }

                // Удаляем снизу вверх, чтобы индексы строк не сдвигались
                // Не Node.RemoveNode(): для последнего узла он удаляет и строку итогов
                foreach (Row r in rowsToRemove.OrderByDescending(x => x.Index))
                    gridDocumentTypes.Rows.Remove(r);

                // Был удалён последний узел: курсор не должен остаться на строке итогов
                int lastRow = gridDocumentTypes.Rows.Count - gridDocumentTypes.Footers.Descriptions.Count - 1;
                if (gridDocumentTypes.Row > lastRow && lastRow >= gridDocumentTypes.Rows.Fixed)
                    gridDocumentTypes.Row = lastRow;

                // Номера отмеченных строк после удаления устарели
                gridDocumentTypes.SelectedRows?.Clear();
            }
            finally
            {
                gridDocumentTypes.EndUpdate();
            }
        }

        public void ShowStatuses(TreeDocumentType documentType)
        {
            using var form = new DocumentStatusesForm { DocumentTypeId = documentType.Id, BaseTypeId = documentType.BaseTypeId, ViewOnly = !CanEdit || documentType.IsLocked };
            form.Text = $"Статусы: {documentType.Name}";
            form.ShowDialog(this);
        }

        public StatusTransferChoice? ChooseTransferTargets(TreeDocumentType source, IReadOnlyList<TreeDocumentType> types)
        {
            using var form = new StatusTransferForm(source, types);
            return form.ShowDialog(this) == DialogResult.OK ? form.Choice : null;
        }

        public void CloseWithResult(DialogResult result)
        {
            DialogResult = result;
            Close();
        }

        #endregion

        #region IDocumentTypeDialogs

        public DocumentType? EditDocumentType(DocumentType documentType, bool isNew)
        {
            // Редактируем копию, чтобы отмена не меняла данные
            // Проверенный и утверждённый — только просмотр
            bool canEdit = CanEdit && documentType.Checked == null && documentType.Approved == null;
            using var form = new DocumentTypeForm
            {
                EditMode = canEdit,
                ViewOnly = !canEdit,
                ShowIsContract = IsContractsBranch,
                DocumentType = documentType.Clone(),
                Text = isNew ? "Новый тип документа" : "Тип документа"
            };
            return form.ShowDialog(this) == DialogResult.OK ? form.DocumentType : null;
        }

        public void ShowMessage(string text, string caption = "") => MessageBox.Show(text, caption);

        public bool Confirm(string text, string caption = "") =>
            MessageBox.Show(text, caption, MessageBoxButtons.YesNo, MessageBoxIcon.Question) == DialogResult.Yes;

        #endregion

        #region Обработчики событий формы

        private void ContractTypesForm_Load(object sender, EventArgs e)
        {
            Utils.SetBusy(true, sender);
            toolStrip1.Enabled = false;
            ViewLoaded?.Invoke(this, EventArgs.Empty);
            toolStrip1.Enabled = true;
            Utils.SetBusy(false, sender);

        }

        private void toolStripButtonRefresh_Click(object sender, EventArgs e)
        {
            RefreshRequested?.Invoke(this, EventArgs.Empty);
        }

        private void toolStripButtonNew_Click(object sender, EventArgs e)
        {
            CreateRequested?.Invoke(this, EventArgs.Empty);
        }

        private void toolStripButtonEdit_Click(object sender, EventArgs e)
        {
            EditRequested?.Invoke(this, EventArgs.Empty);
        }

        private void toolStripButtonDelete_Click(object sender, EventArgs e)
        {
            DeleteRequested?.Invoke(this, EventArgs.Empty);
        }

        private void toolStripButtonStatuses_Click(object sender, EventArgs e)
        {
            StatusesRequested?.Invoke(this, EventArgs.Empty);
        }

        private void toolStripButtonTransfer_Click(object sender, EventArgs e)
        {
            TransferRequested?.Invoke(this, EventArgs.Empty);
        }

        // С Ctrl отметка снимается
        private void toolStripButtonApprove_Click(object sender, EventArgs e)
        {
            StateRequested?.Invoke(this, new DocumentTypeStateEventArgs(approve: true, value: !CtrlPressed));
        }

        private void toolStripButtonChecked_Click(object sender, EventArgs e)
        {
            StateRequested?.Invoke(this, new DocumentTypeStateEventArgs(approve: false, value: !CtrlPressed));
        }

        private static bool CtrlPressed => (ModifierKeys & Keys.Control) == Keys.Control;

        /// <summary>
        /// Узел отпущен над другим узлом: перенос — после подтверждения. «...» — перенос в корень.
        /// </summary>
        private void smartGridDocumentTypes_BeforeNodeMove(Node currentNode, Node parentNode, ref bool allowMove)
        {
            allowMove = false;
            if (currentNode?.Key is not TreeDocumentType item || item.Id == 0) return;
            if (parentNode?.Key is not TreeDocumentType target) return;
            if (gridDocumentTypes.IsSubroot(currentNode, parentNode)) return;     // в собственную ветку нельзя
            if (item.IsLocked)
            {
                string state = item.IsApproved ? "утверждён" : "проверен";
                ShowMessage($"Тип «{item.Name}» {state}: сначала снимите отметку.", "Перенос типа документа");
                return;
            }

            string text = target.Id == 0
                ? $"Перенести «{item.Name}» в корень дерева?"
                : $"Перенести «{item.Name}» в «{target.Name}»?";
            if (currentNode.Children > 0) text += Environment.NewLine + "Подчинённые типы переносятся вместе с ним.";
            allowMove = Confirm(text, "Перенос типа документа");
        }

        /// <summary>
        /// Перенос сохраняется на сервере асинхронно; при отказе презентер покажет причину и перечитает дерево.
        /// </summary>
        private void smartGridDocumentTypes_AfterNodeMove(Node currentNode, Node parentNode, ref bool allowMove)
        {
            if (currentNode?.Key is not TreeDocumentType item) return;

            int newParentId = parentNode?.Key is TreeDocumentType parent ? parent.Id : 0;
            item.ParentId = newParentId;

            parentNode!.Expanded = true;                         // перенесённый узел остаётся на виду и текущим
            gridDocumentTypes.Row = currentNode.Row.Index;

            NodeMoved?.Invoke(this, new DocumentTypeMovedEventArgs(item.Id, newParentId));
        }

        private void smartGridDocumentTypes1_DoubleClick(object sender, EventArgs e)
        {
            Point pt = gridDocumentTypes.PointToClient(Control.MousePosition);
            HitTestInfo hit = gridDocumentTypes.HitTest(pt);

            if (hit.Row < gridDocumentTypes.Rows.Fixed) return;
            if (hit.Row + 1 > gridDocumentTypes.Rows.Count - gridDocumentTypes.Footers.Descriptions.Count) return;
            if (CurrentItem == null) return;

            if (DialogMode)
                ItemDoubleClicked?.Invoke(this, EventArgs.Empty);
            else
                EditRequested?.Invoke(this, EventArgs.Empty);
        }

        private void toolStripButtonPath_Click(object sender, EventArgs e)
        {
            if (!toolStripButtonPath.Checked)
            {
                gridDocumentTypes.BeginUpdate();
                foreach (var row in gridDocumentTypes.Rows.Cast<Row>())
                    if (row.IsNode) row.Visible = true;
                gridDocumentTypes.EndUpdate();
            }
            else
            {
                IsolateCurrentBranch(gridDocumentTypes);
            }
        }

        private void gridDocumentTypes_OwnerDrawCell(object sender, OwnerDrawCellEventArgs e)
        {
            if (e.Row < gridDocumentTypes.Rows.Fixed) return;
            if (gridDocumentTypes.Cols[e.Col].Name != "IsContract") return;

            // Признак «это Контракт» показываем только у контрактов с формой
            TreeDocumentType? item = ItemAt(e.Row);
            if (item == null || item.Code == null || !item.Code.Contains("Contract") || string.IsNullOrEmpty(item.Form))
                gridDocumentTypes[e.Row, e.Col] = null;
        }

        #endregion

        #region Вспомогательные методы грида

        /// <summary>Тип документа в строке грида; null — строка не узел дерева или вне диапазона.</summary>
        private TreeDocumentType? ItemAt(int row)
        {
            if (row < gridDocumentTypes.Rows.Fixed || row >= gridDocumentTypes.Rows.Count) return null;

            Row r = gridDocumentTypes.Rows[row];
            return r.IsNode ? r.Node?.Key as TreeDocumentType : null;
        }

        private void FillRow(int row, TreeDocumentType item)
        {
            gridDocumentTypes.Rows[row].Node.Data = item.Name;
            gridDocumentTypes.Rows[row]["ParentNames"] = item.ParentNames;
            gridDocumentTypes.Rows[row]["Id"] = item.Id;
            gridDocumentTypes.Rows[row]["Code"] = item.Code;
            gridDocumentTypes.Rows[row]["Form"] = item.Form;
            gridDocumentTypes.Rows[row]["State"] = item.State;
        }

        private void ConfigureLevels(int maxLevel)
        {
            toolStripButtonLevels.DropDownItems.Clear();
            for (int i = 1; i <= maxLevel; i++)
            {
                var levelItem = new ToolStripMenuItem($"Уровень {i}");
                int level = i;
                levelItem.Click += (s, e) =>
                {
                    gridDocumentTypes.BeginUpdate();
                    gridDocumentTypes.ExpandByLevel(level);
                    if (toolStripButtonPath.Checked) toolStripButtonPath.Checked = false;
                    gridDocumentTypes.EndUpdate();
                };
                toolStripButtonLevels.DropDownItems.Add(levelItem);
            }
        }

        private void IsolateCurrentBranch(SmartLib.SmartGrid grid)
        {
            if (grid.Row < grid.Rows.Fixed) return;

            Node selectedNode = grid.Rows[grid.Row].Node;
            if (selectedNode == null) return;

            grid.BeginUpdate();
            try
            {
                var visibleRowIndices = new HashSet<int> { selectedNode.Row.Index };

                Node parent = selectedNode.Parent;
                while (parent != null)
                {
                    visibleRowIndices.Add(parent.Row.Index);
                    parent = parent.Parent;
                }

                AddChildrenRowIndices(selectedNode, visibleRowIndices);

                for (int i = grid.Rows.Fixed; i < grid.Rows.Count; i++)
                    grid.Rows[i].Visible = visibleRowIndices.Contains(i);
            }
            finally
            {
                grid.EndUpdate();
            }
        }

        private void AddChildrenRowIndices(Node node, HashSet<int> indices)
        {
            foreach (Node child in node.Nodes)
            {
                indices.Add(child.Row.Index);
                if (child.Nodes.Length > 0)
                    AddChildrenRowIndices(child, indices);
            }
        }

        #endregion
    }
}
