using C1.Win.FlexGrid;
using GrpcCommonNet.Library.Common;
using GrpcWinForms.Objects.DocumentTypes.Presenters;

namespace GrpcWinForms.Objects.DocumentTypes.Views.Forms
{
    /// <summary>
    /// Схема переходов типа документа: строка — «из статуса», столбец — «в статус».
    /// Щелчок по ячейке включает или выключает переход; изменение сохраняется сразу.
    /// </summary>
    public partial class DocumentStatusTransitionsForm : Form, IDocumentStatusTransitionsView
    {
        private readonly DocumentStatusTransitionsPresenter presenter;
        private readonly CellStyle selfStyle;

        private List<DocumentStatus> statuses = new();
        private readonly HashSet<(int From, int To)> pairs = new();

        /// <summary>Тип документа, переходы которого показываются. Задаётся до показа формы.</summary>
        public int DocumentTypeId { get; set; }

        public event EventHandler? ViewLoaded;
        public event EventHandler? RefreshRequested;
        public event EventHandler<TransitionsChangedEventArgs>? TransitionsChangeRequested;

        public DocumentStatusTransitionsForm()
        {
            InitializeComponent();

            selfStyle = gridMatrix.Styles.Add("Self");
            selfStyle.BackColor = SystemColors.ControlLight;
            gridMatrix.Styles.Fixed.WordWrap = true;

            presenter = new DocumentStatusTransitionsPresenter(this);
        }

        #region IDocumentStatusTransitionsView

        public void ShowMatrix(IList<DocumentStatus> newStatuses, IList<DocumentStatusTransition> transitions)
        {
            statuses = newStatuses.OrderBy(s => s.Order).ToList();
            pairs.Clear();
            foreach (DocumentStatusTransition t in transitions)
                pairs.Add((t.FromStatusId, t.ToStatusId));

            int n = statuses.Count;
            gridMatrix.BeginUpdate();
            try
            {
                gridMatrix.Rows.Count = n + 1;
                gridMatrix.Cols.Count = n + 1;
                gridMatrix.Rows.Fixed = 1;
                gridMatrix.Cols.Fixed = 1;

                gridMatrix[0, 0] = "из \\ в";
                for (int i = 0; i < n; i++)
                {
                    gridMatrix[i + 1, 0] = statuses[i].Name;
                    gridMatrix[0, i + 1] = statuses[i].Name;
                    gridMatrix.Cols[i + 1].Width = 90;
                    gridMatrix.Cols[i + 1].TextAlign = TextAlignEnum.CenterCenter;
                }
                gridMatrix.Rows[0].Height = 40;

                for (int r = 1; r <= n; r++)
                    FillRow(r);

                gridMatrix.AutoSizeCol(0);
            }
            finally
            {
                gridMatrix.EndUpdate();
            }
        }

        public void ReplaceTransitionsFrom(int fromStatusId, IList<DocumentStatusTransition> transitions)
        {
            pairs.RemoveWhere(p => p.From == fromStatusId);
            foreach (DocumentStatusTransition t in transitions)
                pairs.Add((t.FromStatusId, t.ToStatusId));

            int index = statuses.FindIndex(s => s.Id == fromStatusId);
            if (index >= 0) FillRow(index + 1);
        }

        public void ShowWarnings(string text) => labelWarnings.Text = text;

        public void ShowMessage(string text, string caption = "") => MessageBox.Show(this, text, caption);

        #endregion

        #region Обработчики событий формы

        private void DocumentStatusTransitionsForm_Load(object? sender, EventArgs e)
        {
            ViewLoaded?.Invoke(this, EventArgs.Empty);
        }

        private void btnRefresh_Click(object? sender, EventArgs e)
        {
            RefreshRequested?.Invoke(this, EventArgs.Empty);
        }

        private void gridMatrix_MouseClick(object? sender, MouseEventArgs e)
        {
            if (e.Button != MouseButtons.Left || ViewOnly) return;

            HitTestInfo hit = gridMatrix.HitTest(e.Location);
            int r = hit.Row, c = hit.Column;
            if (r < 1 || c < 1 || r > statuses.Count || c > statuses.Count || r == c) return;

            int from = statuses[r - 1].Id, to = statuses[c - 1].Id;
            var targets = pairs.Where(p => p.From == from).Select(p => p.To).ToList();
            if (!targets.Remove(to)) targets.Add(to);

            TransitionsChangeRequested?.Invoke(this, new TransitionsChangedEventArgs(from, targets));
        }

        #endregion

        /// <summary>Галочки одной строки матрицы; диагональ (переход в себя) недоступна.</summary>
        private void FillRow(int r)
        {
            int from = statuses[r - 1].Id;
            for (int c = 1; c <= statuses.Count; c++)
            {
                if (r == c)
                {
                    gridMatrix.SetCellCheck(r, c, CheckEnum.None);
                    gridMatrix.SetCellStyle(r, c, selfStyle);
                    continue;
                }
                int to = statuses[c - 1].Id;
                gridMatrix.SetCellCheck(r, c, pairs.Contains((from, to)) ? CheckEnum.Checked : CheckEnum.Unchecked);
            }
        }
    }
}
