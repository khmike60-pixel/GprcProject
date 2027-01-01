using C1.Win.FlexGrid;
using GrpcCommonNet.Library.Common;
using GrpcWinForms.Controls.PermissionManager;
using GrpcWinForms.Objects.Currencies.Presenters;
using GrpcWinForms.Objects.Currencies.Views;
using GrpcWinForms.Objects.SalePurchaseTypes.Models;
using GrpcWinForms.Objects.SalePurchaseTypes.Presenters;
using GrpcWinForms.Objects.SalePurchaseTypes.Views;
using SmartLib;
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Data;
using System.Drawing;
using System.Linq;
using System.Text;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace GrpcWinForms.Objects.SalePurchaseTypes.Forms
{
    public partial class SalePurchaseTypesForm : Form, ISalePurchaseTypesView
    {
        private readonly SalePurchaseTypesPresenter _presenter;

        public bool DialogMode = false;

        #region ISalePurchaseTypesView

        private BindingList<SalePurchaseType> _types = [];
        BindingList<SalePurchaseType> ISalePurchaseTypesView.SalePurchaseTypes
        { get => _types; set { _types = value; gridSalePurchaseTypes.BindList(_types); } }

        private BindingList<CurrencyUsing> _currencies = [];
        BindingList<CurrencyUsing> ISalePurchaseTypesView.Currencies
        { get => _currencies; set { _currencies = value; gridSalePurchaseCurrencies.BindList(_currencies); UpdateCurrencyButtons(); } }

        public SalePurchaseType? CurrentType => gridSalePurchaseTypes.ItemAt<SalePurchaseType>(gridSalePurchaseTypes.Row);

        void ISalePurchaseTypesView.InsertType(SalePurchaseType type) => gridSalePurchaseTypes.InsertBeforeCurrent(_types, type);

        void ISalePurchaseTypesView.ReplaceType(SalePurchaseType oldType, SalePurchaseType newType) =>
            gridSalePurchaseTypes.ReplaceItem(_types, oldType, newType);

        void ISalePurchaseTypesView.ReplaceTypes(IReadOnlyList<(SalePurchaseType Old, SalePurchaseType New)> types)
        {
            gridSalePurchaseTypes.ReplaceItems(_types, types);
            UpdateCurrencyButtons();
        }

        IReadOnlyList<SalePurchaseType> ISalePurchaseTypesView.SelectedTypes
        {
            get
            {
                List<SalePurchaseType> marked = gridSalePurchaseTypes.MarkedItems<SalePurchaseType>();
                if (marked.Count == 0 && CurrentType is { } current) marked.Add(current);
                return marked;
            }
        }

        SalePurchaseType? ISalePurchaseTypesView.EditType(SalePurchaseType? type)
        {
            using SalePurchaseTypeForm form = type == null ? SalePurchaseTypeForm.ForNew() : SalePurchaseTypeForm.ForEdit(type);
            form.ViewOnly = !CanEdit || type != null && IsLocked(type);
            return form.ShowDialog(this) == DialogResult.OK ? form.SavedType : null;
        }

        IReadOnlyList<CurrencyUsing> ISalePurchaseTypesView.SelectedCurrencies
        {
            get
            {
                List<CurrencyUsing> marked = gridSalePurchaseCurrencies.MarkedItems<CurrencyUsing>();
                if (marked.Count == 0
                    && gridSalePurchaseCurrencies.ItemAt<CurrencyUsing>(gridSalePurchaseCurrencies.Row) is { } current)
                    marked.Add(current);
                return marked;
            }
        }

        Currency? ISalePurchaseTypesView.ChooseCurrency()
        {
            using var form = new CurrenciesForm { DialogMode = true, StartPosition = FormStartPosition.CenterParent };
            return form.ShowDialog(this) == DialogResult.OK ? form.SelectedItem : null;
        }

        void ISalePurchaseTypesView.AppendCurrency(CurrencyUsing currency)
        {
            _currencies.Add(currency);
            int row = gridSalePurchaseCurrencies.RowOf(currency);
            if (row >= 0) gridSalePurchaseCurrencies.Row = row;
        }

        void ISalePurchaseTypesView.RemoveCurrencies(IReadOnlyList<CurrencyUsing> currencies)
        {
            HashSet<int> ids = currencies.Select(c => c.Id).ToHashSet();
            gridSalePurchaseCurrencies.RemoveItems(_currencies, _currencies.Where(c => ids.Contains(c.Id)).ToList());
        }

        bool ISalePurchaseTypesView.Confirm(string question) =>
            MessageBox.Show(this, question, Text, MessageBoxButtons.OKCancel, MessageBoxIcon.Question) == DialogResult.OK;

        void ISalePurchaseTypesView.ShowMessage(string message) =>
            MessageBox.Show(this, message, Text, MessageBoxButtons.OK, MessageBoxIcon.Information);

        void ISalePurchaseTypesView.ShowError(string message) =>
            MessageBox.Show(this, message, Text, MessageBoxButtons.OK, MessageBoxIcon.Error);

        #endregion

        protected override string? RightCode => GlobalRights.SalePurchaseTypes;

        /// <summary>«Редактировать» остаётся: без права и у проверенного или утверждённого типа карточка открывается для просмотра.</summary>
        protected override void ApplyRights(bool canEdit)
        {
            toolStripButtonNew.Enabled = canEdit;
            toolStripButtonDelete.Enabled = canEdit;
            toolStripButtonChecked.Enabled = CanCheck;
            toolStripButtonApprove.Enabled = CanApprove;
            UpdateCurrencyButtons();
        }

        /// <summary>Проверенный или утверждённый тип закрыт вместе со списком валют, пока отметка не снята.</summary>
        private static bool IsLocked(SalePurchaseType type) => type.Checked || type.Confirmed;

        /// <summary>Используемые валюты: «Новый» и «Удалить» — по праву и отметкам текущего типа.</summary>
        private void UpdateCurrencyButtons() =>
            toolStripButton2.Enabled = toolStripButton5.Enabled = CanEdit && CurrentType is { } type && !IsLocked(type);

        private static bool CtrlPressed => (ModifierKeys & Keys.Control) == Keys.Control;

        #region Конструктор
        public SalePurchaseTypesForm()
        {
            InitializeComponent();
            _presenter = new SalePurchaseTypesPresenter(this);
            // С Ctrl отметка снимается
            toolStripButtonApprove.Click += async (s, e) => await _presenter.SetStateAsync(approve: true, value: !CtrlPressed);
            toolStripButtonChecked.Click += async (s, e) => await _presenter.SetStateAsync(approve: false, value: !CtrlPressed);
        }

        #endregion


        #region Основные методы
        private async void SalePurchaseTypesForm_Load(object sender, EventArgs e) => await _presenter.RefreshAsync();

        private async void toolStripButtonRefresh_Click(object sender, EventArgs e) => await _presenter.RefreshAsync();

        private void gridSalePurchaseTypes_RowColChange(object sender, EventArgs e)
        {
            if (CurrentType != null) _presenter.ShowCurrencies();
        }

        private void gridSalePurchaseTypes_DoubleClick(object sender, EventArgs e)
        {
            if (gridSalePurchaseTypes.ItemAt<SalePurchaseType>(gridSalePurchaseTypes.MouseRow) != null) _presenter.Edit();
        }

        private void gridSalePurchaseTypes_GetUnboundValue(object sender, UnboundValueEventArgs e)
        {
            string field = gridSalePurchaseTypes.Cols[e.Col].Name;
            SalePurchaseType type = gridSalePurchaseTypes.ItemAt<SalePurchaseType>(e.Row);
            if (type == null) return;
            try
            {
                switch (field)
                {
                    case "Name":
                        e.Value = type.Name;
                        break;
                    case "State":           // «■» — утверждён, «+» — проверен
                        e.Value = type.Confirmed ? "■" : type.Checked ? "+" : string.Empty;
                        break;
                    case "Id":
                        e.Value = type.Id;
                        break;
                    case "CountryCode":
                        e.Value = type.Country.Code2;
                        break;
                    case "colCurrency":
                        e.Value = type.Currency.Abbrev;
                        break;
                    case "colCurrencyMain":
                        e.Value = type.CurrencyMain.Abbrev;
                        break;
                    case "colCurrencySalary":
                        e.Value = type.CurrencySalary.Abbrev;
                        break;
                    case "colCurrencyCross":
                        e.Value = type.CurrencyCross.Abbrev;
                        break;

                }
            }
            catch (Exception ex)
            {
                MessageBox.Show(ex.Message);
            }
        }

        private void toolStripButtonNew_Click(object sender, EventArgs e) => _presenter.New();

        private void toolStripButtonEdit_Click(object sender, EventArgs e) => _presenter.Edit();

        private async void toolStripButton2_Click(object sender, EventArgs e) => await _presenter.AddCurrencyAsync();

        private async void toolStripButton5_Click(object sender, EventArgs e) => await _presenter.DeleteCurrenciesAsync();

        private async void toolStripButton6_Click(object sender, EventArgs e) => await _presenter.RefreshCurrenciesAsync();

        private void toolStripButtonDelete_Click(object sender, EventArgs e)
        {
            MessageBox.Show(this, "Удаление типа пока не реализовано.", Text, MessageBoxButtons.OK, MessageBoxIcon.Information);
        }

        #endregion

    }
}
