using GrpcWinForms.Objects.Statuses.Models;
using GrpcWinForms.Objects.Statuses.Presenters;

namespace GrpcWinForms.Objects.Statuses.Views
{
    /// <summary>
    /// Универсальная форма статусов документа (любой вид документа — через IStatusSource).
    /// Статусы представления — по StatusControl на каждый, в порядке статусов.
    /// Пройденные статусы отмечены. Снять отметку текущего статуса — вернуть документ назад;
    /// отметить статус впереди — перевести в него (один переход). Дату нового статуса можно изменить,
    /// причина обязательна для «Отклонен». OK записывает переход; Cancel ничего не меняет.
    /// Правила — в SetStatusPresenter / StatusFormModel.
    /// </summary>
    public partial class SetStatusForm : Form, ISetStatusView
    {
        private readonly SetStatusPresenter presenter;
        private readonly List<StatusControl> statusControls = new();

        public SetStatusForm(IStatusSource source)
        {
            InitializeComponent();
            presenter = new SetStatusPresenter(this, source);

            Load += (s, e) => ViewLoaded?.Invoke(this, EventArgs.Empty);
            btnOk.Click += (s, e) => OkClicked?.Invoke(this, EventArgs.Empty);
            btnCancel.Click += (s, e) => CancelClicked?.Invoke(this, EventArgs.Empty);
        }

        /// <summary>Открывает форму статусов модально. true — статус изменён.</summary>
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
                lDocument.Value = value;
                lNumberDate.Left = lDocument.Right + 4;
            }
        }

        public string DocumentNumberDate
        {
            set
            {
                lNumberDate.Text = value;
                lNumberDate.Left = lDocument.Right + 4;
            }
        }

        public bool OkEnabled { set => btnOk.Enabled = value; }

        public string Hint
        {
            set
            {
                lHint.Text = value ?? string.Empty;
                lHint.Value = value ?? string.Empty;
            }
        }

        public string Reason
        {
            get => tbReason.Text;
            set => tbReason.Text = value;
        }

        public bool ReasonEnabled
        {
            set
            {
                tbReason.Enabled = value;
                lReason.ForeColor = value ? SystemColors.ControlText : SystemColors.GrayText;
            }
        }

        public void ShowStatuses(IReadOnlyList<StatusRow> rows)
        {
            if (statusControls.Count != rows.Count)
                CreateStatusControls(rows.Count);

            for (int i = 0; i < rows.Count; i++)
                statusControls[i].Bind(rows[i]);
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
        public event EventHandler? OkClicked;
        public event EventHandler? CancelClicked;
        public event EventHandler<StatusCheckEventArgs>? StatusCheckChanged;
        public event EventHandler<StatusDateEventArgs>? StatusDateChanged;

        #endregion

        private void CreateStatusControls(int count)
        {
            pnlStatuses.SuspendLayout();
            foreach (var control in statusControls) control.Dispose();
            statusControls.Clear();
            pnlStatuses.Controls.Clear();

            for (int i = 0; i < count; i++)
            {
                var control = new StatusControl { Margin = new Padding(0, 0, 0, 2) };
                control.CheckChanged += (s, e) => StatusCheckChanged?.Invoke(this, e);
                control.DateChanged += (s, e) => StatusDateChanged?.Invoke(this, e);
                statusControls.Add(control);
                pnlStatuses.Controls.Add(control);
            }
            pnlStatuses.ResumeLayout(true);

            // Высота формы — по числу статусов (не больше рабочей области экрана)
            if (statusControls.Count > 0)
            {
                int rowsHeight = statusControls.Sum(c => c.Height + c.Margin.Vertical) + 4;
                int extra = ClientSize.Height - pnlStatuses.Height;
                int maxHeight = Screen.FromControl(this).WorkingArea.Height - 100;
                ClientSize = new Size(ClientSize.Width, Math.Min(extra + rowsHeight, maxHeight));
            }
        }
    }
}
