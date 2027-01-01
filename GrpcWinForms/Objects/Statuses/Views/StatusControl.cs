using GrpcWinForms.Objects.Statuses.Models;

namespace GrpcWinForms.Objects.Statuses.Views
{
    /// <summary>
    /// Один статус в форме статусов.
    ///   lNameStatus — наименование статуса в представлении; текущий статус — жирным.
    ///   chkSelected — статус пройден или выбран как новый. Text — аббревиатура того, кто перевёл
    ///       (у выбранного сейчас — текущего пользователя).
    ///   dtSelected  — дата и время статуса (у черновика — только дата). Редактируется только у выбранного нового статуса.
    ///   dtAuditInfo — когда реально записан переход (create_at), только чтение. Подсказка — кто, система, причина.
    /// Состояние задаёт Bind (из StatusFormModel); действия пользователя — события CheckChanged / DateChanged.
    /// Наименование статуса видно всегда (сам контрол не отключается).
    /// </summary>
    public partial class StatusControl : UserControl
    {
        private readonly ToolTip toolTip = new();
        private bool binding;
        private Font? boldFont;
        private DateTime? boundDate;

        public StatusControl()
        {
            InitializeComponent();
            Disposed += (s, e) => { toolTip.Dispose(); boldFont?.Dispose(); };
            chkSelected.CheckedChanged += (s, e) =>
            {
                if (!binding) CheckChanged?.Invoke(this, new StatusCheckEventArgs(StatusId, chkSelected.Checked));
            };
            dtSelected.Validated += (s, e) =>
            {
                if (!binding && !dtSelected.ReadOnly && !Equals(dtSelected.Value is DateTime d ? d : (DateTime?)null, boundDate))
                    DateChanged?.Invoke(this, new StatusDateEventArgs(StatusId, dtSelected.Value is DateTime v ? v : null));
            };
        }

        /// <summary>Статус строки (id статуса типа документа).</summary>
        public int StatusId { get; private set; }

        public event EventHandler<StatusCheckEventArgs>? CheckChanged;
        public event EventHandler<StatusDateEventArgs>? DateChanged;

        public void Bind(StatusRow row)
        {
            binding = true;
            try
            {
                StatusId = row.Id;
                lNameStatus.Text = row.Name;
                lNameStatus.Value = row.Name;
                boldFont ??= new Font(Font, FontStyle.Bold);
                lNameStatus.Font = row.IsCurrent ? boldFont : Font;

                chkSelected.Checked = row.Checked;
                chkSelected.Text = row.CheckText;
                chkSelected.Enabled = row.CheckEnabled;

                boundDate = row.Date;
                // Дата черновика — дата документа, времени у неё нет
                dtSelected.DisplayFormat.FormatType = row.Code == "DRAFT"
                    ? C1.Win.Input.FormatType.ShortDate
                    : C1.Win.Input.FormatType.ShortDateShortTime;
                dtSelected.Value = row.Date.HasValue ? row.Date.Value : DBNull.Value;
                dtSelected.ReadOnly = !row.DateEditable;

                dtAuditInfo.Value = row.AuditDate.HasValue ? row.AuditDate.Value : DBNull.Value;
                toolTip.SetToolTip(dtAuditInfo, row.AuditHint);
                toolTip.SetToolTip(chkSelected, row.AuditHint);

                bool available = row.CheckEnabled || row.DateEditable;
                lNameStatus.ForeColor = available || row.Checked ? SystemColors.ControlText : SystemColors.GrayText;
            }
            finally
            {
                binding = false;
            }
        }
    }
}
