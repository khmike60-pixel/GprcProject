using GrpcWinForms.Controls.PermissionManager;
using C1.Win.FlexGrid;
using Google.Protobuf.WellKnownTypes;
using GrpcCommonNet.Library.Application;
using GrpcCommonNet.Library.Currency;
using GrpcCommonNet.Library.Common;
using GrpcWinForms.Models;
using GrpcWinForms.Objects.Applications.Forms;
using GrpcWinForms.Objects.Currencies.Views;
using GrpcWinForms.Objects.Currencies.Presenters;
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Threading.Tasks;
using System.Windows.Forms;
using GrpcWinForms.GrpcUtils;
using GrpcWinForms.Objects.Currencies.Views.Interfaces;

namespace GrpcWinForms.Objects.Currencies.Views
{
    public partial class CurrenciesForm : Form, ICurrenciesView
    {
        #region Свойства

        private BindingList<Currency> currencies;
        private Currency selectedItem = null;
        private readonly CurrenciesPresenter _presenter;

        public Currency SelectedItem { get { return selectedItem; } }
        public bool DialogMode { get; set; }

        // ICurrenciesView implementation
        public bool IncludeInvisible => checkIncludeInvisible.Checked;
        public string CurrencyAbbrev => textAbbrev.Text;
        BindingList<Currency> ICurrenciesView.Currencies { get => currencies; set { currencies = value; gridCurrencies.BindList(currencies); } }
        public int RowSel => gridCurrencies.RowSel;
        public int CurrentIndex => gridCurrencies.IndexOfRow(currencies, gridCurrencies.RowSel);
        public IList<Currency> CheckedCurrencies => gridCurrencies.MarkedItems<Currency>();
        public IList<int> SelectedRows
        {
            get
            {
                var list = new List<int>();
                foreach (var i in gridCurrencies.SelectedRows) list.Add(Convert.ToInt32(i));
                return list;
            }
            set
            {
                gridCurrencies.SelectedRows.Clear();
                foreach (var i in value) gridCurrencies.SelectedRows.Add(i);
            }
        }

        #endregion

        #region Конструкторы и метод формы Load
        protected override string? RightCode => GlobalRights.Currencies;

        /// <summary>«Редактировать» остаётся: без права карточка открывается для просмотра.</summary>
        protected override void ApplyRights(bool canEdit)
        {
            toolStripButtonNew.Enabled = canEdit;
            toolStripButtonDouble.Enabled = canEdit;
            toolStripButtonDelete.Enabled = canEdit;
        }

        public CurrenciesForm()
        {
            InitializeComponent();
            _presenter = new CurrenciesPresenter(this);
        }

        private async void CurrenciesForm_Load(object sender, EventArgs e)
        {
            await _presenter.RefreshAsync();
        }

        #endregion

        #region Обработчики событий элементов управления (кнопок)
        private async void toolStripButtonRefresh_Click(object sender, EventArgs e)
        {
            await _presenter.RefreshAsync();
        }

        private async void toolStripButtonNew_Click(object sender, EventArgs e)
        {
            int count = currencies?.Count ?? 0;
            await _presenter.NewAsync();
            if ((currencies?.Count ?? 0) > count && gridCurrencies.Row > gridCurrencies.Rows.Fixed) gridCurrencies.Row -= 1;
        }

        private async void toolStripButtonEdit_Click(object sender, EventArgs e)
        {
            await _presenter.EditAsync();
        }

        private async void toolStripButtonDelete_Click(object sender, EventArgs e)
        {
            await _presenter.DeleteAsync();
        }

        #endregion

        #region Обработчики событий элементов управления (grid валют)
        private void gridCurrencies_AfterResizeColumn(object sender, RowColEventArgs e)
        {
            gridCurrencies.Cols["Name"].StarWidth = "*";
            var i = gridCurrencies.SelectedRows;
        }

        private async void gridCurrencies_DoubleClick(object sender, EventArgs e)
        {
            if (gridCurrencies.ItemAt<Currency>(gridCurrencies.MouseRow) == null) return;
            if (DialogMode) _presenter.OnItemDoubleClicked();
            else await _presenter.EditAsync();
        }

        #endregion

        // ICurrenciesView helper implementations
        public DialogResult ShowCurrencyDialog(Form form)
        {
            form.ViewOnly = !CanEdit;
            return form.ShowDialog(this);
        }

        public void ShowMessage(string text, string caption = "", MessageBoxButtons buttons = MessageBoxButtons.OK)
        {
            MessageBox.Show(text, caption, buttons);
        }

        public void CloseWithResult(Currency selected)
        {
            selectedItem = selected;
            DialogResult = DialogResult.OK;
            Close();
        }

        public void BeginUpdate()
        {
            gridCurrencies.BeginUpdate();
        }

        public void EndUpdate()
        {
            gridCurrencies.EndUpdate();
        }

        public void SetBusy(bool busy)
        {
            Cursor = busy ? Cursors.WaitCursor : Cursors.Default;
            gridCurrencies.Enabled = !busy;
            toolStrip1.Enabled = !busy;
        }
    }
}