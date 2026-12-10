using GrpcCommonNet.Library.Common;
using GrpcWinForms.Controls;
using GrpcWinForms.Models;
using GrpcWinForms.Objects.DocumentTypes.Presenters;
using System.ComponentModel;

namespace GrpcWinForms.Objects.DocumentTypes.Views.Forms
{
    /// <summary>Справочник статусов документов выбранного типа.</summary>
    public partial class DocumentStatusesForm : Form, IDocumentStatusesView
    {
        private readonly DocumentStatusesPresenter presenter;
        private BindingList<DocumentStatus> statuses = new();
        private List<DocumentStatusTransition> transitions = new();

        /// <summary>Колонка грида со статусами, в которые можно перейти (не связана с данными).</summary>
        private const string NextColumn = "Next";

        /// <summary>Тип документа, статусы которого показываются. Задаётся до показа формы.</summary>
        public int DocumentTypeId { get; set; }

        public event EventHandler? ViewLoaded;
        public event EventHandler? RefreshRequested;
        public event EventHandler? CreateRequested;
        public event EventHandler? EditRequested;
        public event EventHandler? DeleteRequested;
        public event EventHandler<TransitionsChangedEventArgs>? TransitionsChangeRequested;
        public event EventHandler? TransitionsMatrixRequested;

        public DocumentStatusesForm()
        {
            InitializeComponent();
            presenter = new DocumentStatusesPresenter(this);

            grid.OwnerDrawCell += grid_OwnerDrawCell;
            grid.MouseClick += grid_MouseClick;

            var btnTransitions = new ToolStripButton("Схема переходов")
            {
                Name = "btnTransitions",
                DisplayStyle = ToolStripItemDisplayStyle.Text
            };
            btnTransitions.Click += (s, e) => TransitionsMatrixRequested?.Invoke(this, EventArgs.Empty);
            toolStrip1.Items.Add(btnTransitions);
        }

        #region IDocumentStatusesView

        BindingList<DocumentStatus> IDocumentStatusesView.Statuses
        {
            set
            {
                grid.SelectedRows?.Clear();
                statuses = value;
                grid.DataSource = statuses;
            }
        }

        DocumentStatus? IDocumentStatusesView.CurrentStatus => ItemAt(grid.Row);

        IList<DocumentStatus> IDocumentStatusesView.CheckedStatuses
        {
            get
            {
                var result = new List<DocumentStatus>();
                if (grid.SelectedRows == null) return result;

                foreach (int row in grid.SelectedRows)
                {
                    DocumentStatus? status = ItemAt(row);
                    if (status != null) result.Add(status);
                }
                return result;
            }
        }

        int IDocumentStatusesView.NextOrder => statuses.Count == 0 ? 1 : statuses.Max(s => s.Order) + 1;

        void IDocumentStatusesView.InsertStatusBeforeCurrent(DocumentStatus status) =>
            grid.InsertBeforeCurrent(statuses, status);

        void IDocumentStatusesView.ReplaceStatus(DocumentStatus oldStatus, DocumentStatus newStatus) =>
            grid.ReplaceItem(statuses, oldStatus, newStatus);

        void IDocumentStatusesView.RemoveStatuses(IEnumerable<DocumentStatus> removed) =>
            grid.RemoveItems(statuses, removed);

        IList<DocumentStatusTransition> IDocumentStatusesView.Transitions
        {
            set
            {
                transitions = value.ToList();
                grid.Invalidate();
            }
        }

        void IDocumentStatusesView.ReplaceTransitionsFrom(int fromStatusId, IList<DocumentStatusTransition> newTransitions)
        {
            transitions.RemoveAll(t => t.FromStatusId == fromStatusId);
            transitions.AddRange(newTransitions);
            grid.Invalidate();
        }

        void IDocumentStatusesView.ShowTransitionsMatrix()
        {
            using var form = new DocumentStatusTransitionsForm
            {
                DocumentTypeId = DocumentTypeId,
                Text = "Схема переходов — " + Text
            };
            form.ShowDialog(this);
        }

        #endregion

        #region IDocumentStatusDialogs

        public DocumentStatus? EditStatus(DocumentStatus status, bool isNew)
        {
            // Редактируем копию, чтобы отмена не меняла данные в гриде
            using var form = new DocumentStatusForm
            {
                IsNew = isNew,
                Status = status.Clone(),
                Text = isNew ? "Новый статус" : "Статус"
            };
            return form.ShowDialog(this) == DialogResult.OK ? form.Status : null;
        }

        public void ShowMessage(string text, string caption = "") => MessageBox.Show(text, caption);

        public bool Confirm(string text, string caption = "") =>
            MessageBox.Show(text, caption, MessageBoxButtons.YesNo, MessageBoxIcon.Question) == DialogResult.Yes;

        #endregion

        #region Обработчики событий формы

        private void DocumentStatusesForm_Load(object? sender, EventArgs e)
        {
            Utils.SetBusy(true,sender);
            toolStrip1.Enabled = false;
            ViewLoaded?.Invoke(this, EventArgs.Empty);
            toolStrip1.Enabled = true;
            Utils.SetBusy(false,sender);
        }

        private void btnRefresh_Click(object? sender, EventArgs e)
        {
            Utils.SetBusy(true, sender);
            toolStrip1.Enabled = false;
            RefreshRequested?.Invoke(this, EventArgs.Empty);
            toolStrip1.Enabled = true;
            Utils.SetBusy(false, sender);
        }

        private void btnNew_Click(object? sender, EventArgs e)
        {
            CreateRequested?.Invoke(this, EventArgs.Empty);
        }

        private void btnEdit_Click(object? sender, EventArgs e)
        {
            EditRequested?.Invoke(this, EventArgs.Empty);
        }

        private void btnDelete_Click(object? sender, EventArgs e)
        {
            DeleteRequested?.Invoke(this, EventArgs.Empty);
        }

        private void grid_DoubleClick(object? sender, EventArgs e)
        {
            C1.Win.FlexGrid.HitTestInfo hit = grid.HitTest(grid.PointToClient(Control.MousePosition));

            // Заголовок и итоговая строка не открывают редактирование
            if (hit.Row < grid.Rows.Fixed) return;
            if (hit.Row + 1 > grid.Rows.Count - grid.Footers.Descriptions.Count) return;
            if (ItemAt(grid.Row) == null) return;

            EditRequested?.Invoke(this, EventArgs.Empty);
        }

        /// <summary>Колонка «Следующие»: наименования статусов, в которые можно перейти, по порядку.</summary>
        private void grid_OwnerDrawCell(object? sender, C1.Win.FlexGrid.OwnerDrawCellEventArgs e)
        {
            if (e.Col < 0 || e.Col >= grid.Cols.Count || grid.Cols[e.Col].Name != NextColumn) return;

            DocumentStatus? status = ItemAt(e.Row);
            if (status == null) return;

            e.Text = NextText(status.Id);
        }

        /// <summary>Щелчок по ячейке «Следующие» открывает список статусов с галочками.</summary>
        private void grid_MouseClick(object? sender, MouseEventArgs e)
        {
            if (e.Button != MouseButtons.Left) return;

            C1.Win.FlexGrid.HitTestInfo hit = grid.HitTest(e.Location);
            if (hit.Column < 0 || hit.Column >= grid.Cols.Count || grid.Cols[hit.Column].Name != NextColumn) return;

            DocumentStatus? status = ItemAt(hit.Row);
            if (status == null) return;

            ShowNextPopup(status, grid.GetCellRect(hit.Row, hit.Column));
        }

        #endregion

        /// <summary>
        /// Список статусов с галочками под ячейкой. Каждая отметка сохраняется сразу;
        /// список не закрывается после щелчка, чтобы можно было отметить несколько статусов подряд.
        /// </summary>
        private void ShowNextPopup(DocumentStatus from, Rectangle cell)
        {
            var targets = new HashSet<int>(transitions.Where(t => t.FromStatusId == from.Id).Select(t => t.ToStatusId));

            var menu = new ContextMenuStrip { ShowCheckMargin = true, ShowImageMargin = false };
            foreach (DocumentStatus to in statuses.Where(s => s.Id != from.Id).OrderBy(s => s.Order))
            {
                var item = new ToolStripMenuItem(to.Name)
                {
                    CheckOnClick = true,
                    Checked = targets.Contains(to.Id),
                    Tag = to.Id
                };
                item.CheckedChanged += (s, e) =>
                {
                    var ids = menu.Items.OfType<ToolStripMenuItem>().Where(i => i.Checked).Select(i => (int)i.Tag!).ToList();
                    TransitionsChangeRequested?.Invoke(this, new TransitionsChangedEventArgs(from.Id, ids));
                };
                menu.Items.Add(item);
            }

            if (menu.Items.Count == 0)
            {
                menu.Dispose();
                return;
            }

            menu.Closing += (s, e) =>
            {
                if (e.CloseReason == ToolStripDropDownCloseReason.ItemClicked) e.Cancel = true;
            };
            menu.Closed += (s, e) => menu.BeginInvoke(menu.Dispose);
            menu.Show(grid, new Point(cell.Left, cell.Bottom));
        }

        /// <summary>«Следующие» для статуса; без переходов — финальный.</summary>
        private string NextText(int fromStatusId)
        {
            var names = transitions
                .Where(t => t.FromStatusId == fromStatusId)
                .Join(statuses, t => t.ToStatusId, s => s.Id, (t, s) => s)
                .OrderBy(s => s.Order)
                .Select(s => s.Name)
                .ToList();
            return names.Count == 0 ? "— финальный" : string.Join(", ", names);
        }

        /// <summary>Статус в строке грида; null — строка вне диапазона или не содержит данных (заголовок, итоги).</summary>
        private DocumentStatus? ItemAt(int row)
        {
            if (row < grid.Rows.Fixed || row >= grid.Rows.Count) return null;
            return grid.Rows[row].DataSource as DocumentStatus;
        }
    }
}
