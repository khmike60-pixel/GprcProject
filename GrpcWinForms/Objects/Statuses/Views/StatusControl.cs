using GrpcWinForms.Objects.Statuses.Models;

namespace GrpcWinForms.Objects.Statuses.Views
{
    /// <summary>
    /// Один статус в форме статусов.
    ///   lNameStatus — наименование статуса; текущий статус — жирным.
    ///   chkSelected — установлен ли статус. Text — аббревиатура установившего
    ///       (у отметки, поставленной в этом сеансе, — текущего пользователя), иначе пусто.
    ///   dtSelected  — дата вступления статуса в силу (≤ сейчас, не раньше даты предыдущего статуса).
    ///       Редактируется, только пока у статуса нет следующего (это текущий статус).
    ///   dtAuditInfo — когда реально произошёл перевод в статус (create_at из БД), только чтение.
    ///       У ещё не сохранённой отметки пусто. Подсказка — кто перевёл и кто менял дату.
    /// Состояние задаёт Bind (из StatusEditModel); действия пользователя — события CheckChanged / DateChanged.
    /// Если со статусом ничего сделать нельзя — флажок недоступен, дата только для чтения;
    /// наименование статуса видно всегда.
    /// </summary>
    public partial class StatusControl : UserControl
    {
        private readonly ToolTip toolTip = new();
        private bool binding;
        private Font? boldFont;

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

        private DateTime? boundDate;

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
                dtSelected.Value = row.Date.HasValue ? row.Date.Value : DBNull.Value;
                dtSelected.ReadOnly = !row.DateEditable;

                dtAuditInfo.Value = row.AuditDate.HasValue ? row.AuditDate.Value : DBNull.Value;
                toolTip.SetToolTip(dtAuditInfo, row.AuditHint);
                toolTip.SetToolTip(chkSelected, row.AuditHint);

                // Сам контрол не отключаем: у отключённого не видно наименования статуса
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
