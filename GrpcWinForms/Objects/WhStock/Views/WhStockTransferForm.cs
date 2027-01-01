namespace GrpcWinForms.Objects.WhStock.Views
{
    /// <summary>Выбор дня, на конец которого подтверждаются остатки всех складов.</summary>
    public partial class WhStockTransferForm : Form
    {
        private readonly DateTime? confirmedAt;

        public WhStockTransferForm() : this(null)
        {
        }

        public WhStockTransferForm(DateTime? confirmedAt)
        {
            InitializeComponent();
            this.confirmedAt = confirmedAt;
            lblCurrent.Text = confirmedAt == null
                ? "Остатки ещё не подтверждались"
                : $"Сейчас подтверждены на конец дня {confirmedAt:dd.MM.yyyy}";

            // День — только прошедший; по умолчанию — конец прошлого месяца
            DateTime yesterday = DateTime.Today.AddDays(-1);
            DateTime monthEnd = new DateTime(DateTime.Today.Year, DateTime.Today.Month, 1).AddDays(-1);
            dtDate.MaxDate = yesterday;
            dtDate.Value = confirmedAt?.Date >= monthEnd ? yesterday : monthEnd;
            ShowDirection();
        }

        /// <summary>Выбранный день; null — пользователь отказался.</summary>
        public static DateTime? ChooseDate(IWin32Window owner, DateTime? confirmedAt)
        {
            using var form = new WhStockTransferForm(confirmedAt);
            return form.ShowDialog(owner) == DialogResult.OK ? form.dtDate.Value.Date : null;
        }

        /// <summary>Перенос назад — предупреждение: дата подтверждённых остатков станет раньше.</summary>
        private void ShowDirection()
        {
            DateTime date = dtDate.Value.Date;
            lblDirection.Text = confirmedAt == null ? string.Empty
                : date < confirmedAt.Value.Date ? "Перенос назад: остатки рассчитаются от подтверждённых за вычетом операций после выбранного дня."
                : date == confirmedAt.Value.Date ? "Дата та же: добавятся только товары, которых в подтверждённых остатках ещё нет."
                : "Перенос вперёд: остатки рассчитаются от подтверждённых с операциями по выбранный день.";
        }

        private void dtDate_ValueChanged(object? sender, EventArgs e) => ShowDirection();
    }
}
