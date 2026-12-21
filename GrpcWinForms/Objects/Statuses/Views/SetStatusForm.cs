using GrpcWinForms.Objects.Statuses.Models;
using GrpcWinForms.Objects.Statuses.Presenters;

namespace GrpcWinForms.Objects.Statuses.Views
{
    /// <summary>
    /// Универсальная форма статусов документа (любой вид документа — через IStatusSource).
    /// Показывает текущий статус, историю переходов и кнопки переходов, доступных пользователю
    /// в представлении источника. Переход записывается сразу (после подтверждения); форма остаётся
    /// открытой. «Закрыть» — DialogResult.OK, если статус менялся.
    /// </summary>
    public partial class SetStatusForm : Form, ISetStatusView
    {
        private readonly SetStatusPresenter presenter;

        public SetStatusForm(IStatusSource source)
        {
            InitializeComponent();
            SetupHistoryGrid();
            presenter = new SetStatusPresenter(this, source);

            Load += (s, e) => ViewLoaded?.Invoke(this, EventArgs.Empty);
            btnClose.Click += (s, e) => CloseClicked?.Invoke(this, EventArgs.Empty);
            // крестик и Esc: результат как у «Закрыть» — OK, если статус менялся
            FormClosing += (s, e) => { if (presenter.Changed) DialogResult = DialogResult.OK; };
            CancelButton = btnClose;
        }

        /// <summary>Открывает форму статусов модально. true — статус менялся.</summary>
        public static bool Edit(IWin32Window? owner, IStatusSource source)
        {
            using var form = new SetStatusForm(source);
            return (owner == null ? form.ShowDialog() : form.ShowDialog(owner)) == DialogResult.OK;
        }

        #region ISetStatusView

        public string DocumentKind
        {
            set
            {
                lDocument.Text = value;
                lNumberDate.Left = lDocument.Right + 6;
            }
        }

        public string DocumentNumberDate { set => lNumberDate.Text = value; }

        public void ShowCurrent(string name, string shortName, DateTime? date)
        {
            string text = string.IsNullOrWhiteSpace(shortName) ? name : $"{shortName}  {name}";
            lCurrent.Text = date.HasValue ? $"{text}  ({date:dd.MM.yyyy HH:mm})" : text;
        }

        public void ShowHistory(IReadOnlyList<StatusHistoryRow> rows)
        {
            gridHistory.Rows.Count = gridHistory.Rows.Fixed + rows.Count;
            for (int i = 0; i < rows.Count; i++)
            {
                int r = gridHistory.Rows.Fixed + i;
                StatusHistoryRow row = rows[i];
                gridHistory[r, "Date"] = row.Date;
                gridHistory[r, "From"] = row.From;
                gridHistory[r, "To"] = row.To;
                gridHistory[r, "Reason"] = row.Reason;
                gridHistory[r, "Who"] = row.Who;
                gridHistory[r, "WrittenAt"] = row.WrittenAt;
            }
            if (rows.Count > 0) gridHistory.ShowCell(gridHistory.Rows.Count - 1, 0);
        }

        public void ShowTransitions(IReadOnlyList<StatusTransitionItem> transitions)
        {
            pnlTransitions.SuspendLayout();
            foreach (Control c in pnlTransitions.Controls.Cast<Control>().ToList())
                c.Dispose();
            pnlTransitions.Controls.Clear();

            foreach (StatusTransitionItem t in transitions)
            {
                var button = new Button
                {
                    Text = t.Name,
                    Tag = t.Code,
                    AutoSize = true,
                    AutoSizeMode = AutoSizeMode.GrowAndShrink,
                    MinimumSize = new Size(90, 25),
                    UseVisualStyleBackColor = true
                };
                button.Click += (s, e) => TransitionClicked?.Invoke(this, (string)((Button)s!).Tag!);
                pnlTransitions.Controls.Add(button);
            }

            if (transitions.Count == 0)
                pnlTransitions.Controls.Add(new Label
                {
                    Text = "Из текущего статуса в этой форме переходов нет",
                    AutoSize = true,
                    Padding = new Padding(0, 6, 0, 0)
                });
            pnlTransitions.ResumeLayout(true);

            bool any = transitions.Count > 0;
            dtStatus.Enabled = any;
            tbReason.Enabled = any;
        }

        public DateTime StatusDate
        {
            get => dtStatus.Value;
            set => dtStatus.Value = value;
        }

        public string Reason
        {
            get => tbReason.Text;
            set => tbReason.Text = value;
        }

        public bool Confirm(string text, string caption = "") =>
            MessageBox.Show(this, text, caption, MessageBoxButtons.YesNo, MessageBoxIcon.Question) == DialogResult.Yes;

        public void ShowMessage(string text, string caption = "") => MessageBox.Show(this, text, caption);

        public void CloseWithResult(DialogResult result)
        {
            DialogResult = result;
            Close();
        }

        public event EventHandler? ViewLoaded;
        public event EventHandler<string>? TransitionClicked;
        public event EventHandler? CloseClicked;

        #endregion

        private void SetupHistoryGrid()
        {
            gridHistory.Cols.Count = 6;
            gridHistory.Cols.Fixed = 0;
            gridHistory.Rows.Count = 1;
            gridHistory.Rows.Fixed = 1;
            SetColumn(0, "Date", "Дата статуса", 115, typeof(DateTime), "dd.MM.yyyy HH:mm");
            SetColumn(1, "From", "Из статуса", 110, typeof(string), null);
            SetColumn(2, "To", "В статус", 110, typeof(string), null);
            SetColumn(3, "Reason", "Причина", 150, typeof(string), null);
            SetColumn(4, "Who", "Кто", 70, typeof(string), null);
            SetColumn(5, "WrittenAt", "Записано", 115, typeof(DateTime), "dd.MM.yyyy HH:mm");
        }

        private void SetColumn(int index, string name, string caption, int width, System.Type type, string? format)
        {
            var col = gridHistory.Cols[index];
            col.Name = name;
            col.Caption = caption;
            col.Width = width;
            col.DataType = type;
            if (format != null) col.Format = format;
        }
    }
}
