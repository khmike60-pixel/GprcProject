using GrpcCommonNet.Library.Common;
using GrpcWinForms.Controls;
using GrpcWinForms.Objects.DocumentTypes.Presenters;
using System.ComponentModel;

namespace GrpcWinForms.Objects.DocumentTypes.Views.Forms
{
    /// <summary>Справочник статусов документов выбранного типа.</summary>
    public partial class DocumentStatusesForm : Form, IDocumentStatusesView
    {
        private readonly DocumentStatusesPresenter presenter;
        private BindingList<DocumentStatus> statuses = new();

        /// <summary>Тип документа, статусы которого показываются. Задаётся до показа формы.</summary>
        public int DocumentTypeId { get; set; }

        public event EventHandler? ViewLoaded;
        public event EventHandler? RefreshRequested;
        public event EventHandler? CreateRequested;
        public event EventHandler? EditRequested;
        public event EventHandler? DeleteRequested;

        public DocumentStatusesForm()
        {
            InitializeComponent();
            presenter = new DocumentStatusesPresenter(this);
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
            ViewLoaded?.Invoke(this, EventArgs.Empty);
        }

        private void btnRefresh_Click(object? sender, EventArgs e)
        {
            RefreshRequested?.Invoke(this, EventArgs.Empty);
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

        #endregion

        /// <summary>Статус в строке грида; null — строка вне диапазона или не содержит данных (заголовок, итоги).</summary>
        private DocumentStatus? ItemAt(int row)
        {
            if (row < grid.Rows.Fixed || row >= grid.Rows.Count) return null;
            return grid.Rows[row].DataSource as DocumentStatus;
        }
    }
}
