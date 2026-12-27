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
        public event EventHandler<DocumentTypeMovedEventArgs>? NodeMoved;

        public DocumentTypesForm()
        {
            InitializeComponent();
            //loader.Parent = gridDocumentTypes;
            //loader.Size = gridDocumentTypes.Size;

            presenter = new DocumentTypesPresenter(this);
        }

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
                    gridDocumentTypes.Cols[0].Visible = gridDocumentTypes.Cols[1].Visible = true;
                }

                ConfigureLevels(gridDocumentTypes.GetDepth());
            }
            finally
            {
                gridDocumentTypes.EndUpdate();
            }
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
                foreach (Row r in rowsToRemove.OrderByDescending(x => x.Index))
                    r.Node.RemoveNode();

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
            using var form = new DocumentStatusesForm { DocumentTypeId = documentType.Id, BaseTypeId = documentType.BaseTypeId };
            form.Text = $"Статусы: {documentType.Name}";
            form.ShowDialog(this);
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
            using var form = new DocumentTypeForm
            {
                EditMode = true,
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

        private void smartGridDocumentTypes_BeforeNodeMove(Node currentNode, Node parentNode, ref bool allowMove)
        {
        }

        /// <summary>
        /// Перенос сохраняется на сервере асинхронно; при отказе презентер покажет причину и перечитает дерево.
        /// </summary>
        private void smartGridDocumentTypes_AfterNodeMove(Node currentNode, Node parentNode, ref bool allowMove)
        {
            if (currentNode?.Key is not TreeDocumentType item) return;

            int newParentId = parentNode?.Key is TreeDocumentType parent ? parent.Id : 0;
            item.ParentId = newParentId;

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
