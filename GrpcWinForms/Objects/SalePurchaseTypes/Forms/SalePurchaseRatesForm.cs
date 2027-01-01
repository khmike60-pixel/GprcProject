using C1.Win.FlexGrid;
using GrpcCommonNet.Library.Common;
using GrpcWinForms.Controls.PermissionManager;
using GrpcWinForms.Objects.SalePurchaseTypes.Models;
using GrpcWinForms.Objects.SalePurchaseTypes.Presenters;
using GrpcWinForms.Objects.SalePurchaseTypes.Views;
using System.ComponentModel;

namespace GrpcWinForms.Objects.SalePurchaseTypes.Forms
{
    /// <summary>
    /// Курсы используемых валют типа продажи/покупки. Правка — в карточке (SalePurchaseRateForm): запись
    /// сохраняется целиком, потому что новые курсы сразу действуют во всех программах.
    /// </summary>
    public partial class SalePurchaseRatesForm : Form, ISalePurchaseRatesView
    {
        private const int FirstPairColumn = 4;       // Rate0_1; на валюту — две колонки

        private static readonly string[] RateColumns = { "CBRate", "SalaryRate" };
        private static readonly string[] CoefficientColumns =
            { "BankToCashRes", "BankToCashNonres", "CashToBank", "Vat", "OnCost", "MaxProfit" };

        private readonly SalePurchaseRatesPresenter _presenter;
        private BindingList<RateRow> _rates = new();
        private int _pairs;                          // сколько валют у выбранного типа (не больше MaxPairs)
        private bool _updating;                      // список типов меняется из кода

        public SalePurchaseRatesForm()
        {
            InitializeComponent();
            _presenter = new SalePurchaseRatesPresenter(this);
            if (LicenseManager.UsageMode == LicenseUsageMode.Designtime) return;

            // Курсы вводят раз в месяц и реже: с начала прошлого года видна и последняя запись
            periodBox.Period.SetPeriod(new DateTime(DateTime.Today.Year - 1, 1, 1), DateTime.Now);

            gridRates.ZeroVisibleColumns = new[] { "Vat" };       // НДС 0 % — значимая ставка

            cbName.ValueMember = nameof(SalePurchaseType.Id);
            cbName.DisplayMember = nameof(SalePurchaseType.Name);
            cbName.AddFixedColumn().AddColumn(nameof(SalePurchaseType.Name), "Тип продажи/покупки", footer: true);
            cbName.SelectedValueChanged += async (s, e) =>
            {
                if (!_updating) await _presenter.RefreshRatesAsync();
            };

            Load += async (s, e) => await _presenter.LoadAsync();
            btnRefresh.Click += async (s, e) => await _presenter.LoadAsync();
            btnNew.Click += (s, e) => _presenter.New();
            btnEdit.Click += (s, e) => _presenter.Edit();
            btnDelete.Click += async (s, e) => await _presenter.DeleteAsync();
            // С Ctrl отметка снимается
            btnApprove.Click += async (s, e) => await _presenter.SetStateAsync(approve: true, value: !CtrlPressed);
            btnChecked.Click += async (s, e) => await _presenter.SetStateAsync(approve: false, value: !CtrlPressed);
            gridRates.DoubleClick += (s, e) =>
            {
                if (gridRates.ItemAt<RateRow>(gridRates.MouseRow) != null) _presenter.Edit();
            };

            btnRates.Click += (s, e) => SwitchColumns(btnRates, btnCoefficients);
            btnCoefficients.Click += (s, e) => SwitchColumns(btnCoefficients, btnRates);
            ShowColumns();
        }

        #region Права

        protected override string? RightCode => GlobalRights.SalePurchaseRates;

        /// <summary>«Редактировать» остаётся: без права карточка открывается для просмотра.</summary>
        protected override void ApplyRights(bool canEdit)
        {
            btnNew.Enabled = canEdit;
            btnDelete.Enabled = canEdit;
            btnChecked.Enabled = CanCheck;
            btnApprove.Enabled = CanApprove;
        }

        private static bool CtrlPressed => (ModifierKeys & Keys.Control) == Keys.Control;

        #endregion

        #region ISalePurchaseRatesView

        public DateTime DateStart => periodBox.Period.From;
        public DateTime DateEnd => periodBox.Period.To;

        public SalePurchaseType? CurrentType => cbName.GetSelected<SalePurchaseType>();

        void ISalePurchaseRatesView.SetTypes(IReadOnlyList<SalePurchaseType> types)
        {
            _updating = true;
            try
            {
                cbName.ItemsSource = types.ToList();
                if (CurrentType == null) cbName.SelectedItem = types.FirstOrDefault(t => t.Default) ?? types.FirstOrDefault();
            }
            finally
            {
                _updating = false;
            }
        }

        void ISalePurchaseRatesView.ShowType(SalePurchaseType? type)
        {
            txtCountryCode.Value = type?.Country?.Code2 ?? string.Empty;
            txtCurrency.Value = type?.Currency?.Abbrev ?? string.Empty;

            _pairs = Math.Min(type?.CurrenciesUsing.Count ?? 0, RateRow.MaxPairs);
            string[] header = gridRates.Headers[0].Value.Split(';');
            for (int i = 0; i < _pairs; i++)
            {
                string title = $"{type!.CurrenciesUsing[i].Code} / {type.Currency?.Abbrev}";
                for (int col = FirstPairColumn + 2 * i; col < FirstPairColumn + 2 * i + 2; col++)
                    gridRates[0, col] = header[col] = title;
            }
            gridRates.Headers[0].Value = string.Join(";", header);
            ShowColumns();
        }

        BindingList<RateRow> ISalePurchaseRatesView.Rates
        {
            get => _rates;
            set
            {
                _rates = value;
                gridRates.BindList(_rates);
            }
        }

        public RateRow? CurrentRate => gridRates.ItemAt<RateRow>(gridRates.Row);

        IReadOnlyList<RateRow> ISalePurchaseRatesView.SelectedRates
        {
            get
            {
                List<RateRow> marked = gridRates.MarkedItems<RateRow>();
                if (marked.Count == 0 && CurrentRate is { } current) marked.Add(current);
                return marked;
            }
        }

        void ISalePurchaseRatesView.InsertRate(RateRow rate) => gridRates.InsertBeforeCurrent(_rates, rate);

        void ISalePurchaseRatesView.ReplaceRate(RateRow oldRate, RateRow newRate) => gridRates.ReplaceItem(_rates, oldRate, newRate);

        void ISalePurchaseRatesView.ReplaceRates(IReadOnlyList<(RateRow Old, RateRow New)> rates) => gridRates.ReplaceItems(_rates, rates);

        void ISalePurchaseRatesView.RemoveRates(IReadOnlyList<RateRow> rates) => gridRates.RemoveItems(_rates, rates);

        SalePurchaseRate? ISalePurchaseRatesView.EditRate(SalePurchaseType type, SalePurchaseRate? rate, bool isNew)
        {
            using SalePurchaseRateForm form = isNew || rate == null
                ? SalePurchaseRateForm.ForNew(type, rate)
                : SalePurchaseRateForm.ForEdit(type, rate);
            // Проверенные и утверждённые — только просмотр
            form.ViewOnly = !CanEdit || !isNew && (rate?.Checked == true || rate?.Confirmed == true);
            return form.ShowDialog(this) == DialogResult.OK ? form.SavedRate : null;
        }

        bool ISalePurchaseRatesView.Confirm(string question) =>
            MessageBox.Show(this, question, Text, MessageBoxButtons.OKCancel, MessageBoxIcon.Question) == DialogResult.OK;

        void ISalePurchaseRatesView.ShowMessage(string message) =>
            MessageBox.Show(this, message, Text, MessageBoxButtons.OK, MessageBoxIcon.Information);

        void ISalePurchaseRatesView.ShowError(string message) =>
            MessageBox.Show(this, message, Text, MessageBoxButtons.OK, MessageBoxIcon.Error);

        #endregion

        #region Режим просмотра

        /// <summary>Группа колонок включается и выключается; обе сразу выключить нельзя.</summary>
        private void SwitchColumns(ToolStripMenuItem item, ToolStripMenuItem other)
        {
            item.Checked = !item.Checked;
            if (!item.Checked && !other.Checked) other.Checked = true;
            ShowColumns();
        }

        private void ShowColumns()
        {
            foreach (string name in RateColumns) gridRates.Cols[name].Visible = btnRates.Checked;
            foreach (string name in CoefficientColumns) gridRates.Cols[name].Visible = btnCoefficients.Checked;
            for (int i = 0; i < RateRow.MaxPairs; i++)
                gridRates.Cols[FirstPairColumn + 2 * i].Visible = gridRates.Cols[FirstPairColumn + 2 * i + 1].Visible =
                    btnRates.Checked && i < _pairs;
        }

        #endregion
    }
}
