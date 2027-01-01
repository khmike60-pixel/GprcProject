using GrpcCommonNet.Library.Common;
using GrpcWinForms.Models;
using GrpcWinForms.Objects.Currencies.Repositories;
using GrpcWinForms.Objects.Currencies.Views;
using GrpcWinForms.Objects.Locations.Repositories;
using GrpcWinForms.Objects.Locations.Views;
using GrpcWinForms.Objects.SalePurchaseTypes.Repositories;
using SmartLib.Base.SmartBox;
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Data;
using System.Drawing;
using System.Linq;
using System.Text;
using System.Threading.Tasks;
using System.Windows.Forms;
using Country = GrpcCommonNet.Library.Common.Location;     // Location формы — это её координаты

namespace GrpcWinForms.Objects.SalePurchaseTypes.Forms
{
    /// <summary>
    /// Карточка типа продажи/покупки: наименование, страна и валюты. Сохраняет сама: при отказе сервера
    /// остаётся открытой. Страну и валюты используемого типа сервер менять не даёт;
    /// проверенный или утверждённый тип открывается только для просмотра.
    /// </summary>
    public partial class SalePurchaseTypeForm : Form
    {
        private readonly SalePurchaseType source = new();      // исходная запись; новая — без Id

        /// <summary>Сохранённая запись (после OK).</summary>
        public SalePurchaseType? SavedType { get; private set; }

        public SalePurchaseTypeForm()
        {
            InitializeComponent();
            if (LicenseManager.UsageMode == LicenseUsageMode.Designtime) return;

            StartPosition = FormStartPosition.CenterParent;
            CancelButton = btnCancel;
            btnOk.Click += async (s, e) => await SaveAsync();
            btnCancel.Click += (s, e) => { DialogResult = DialogResult.Cancel; Close(); };

            foreach (SmartBox box in CurrencyBoxes) SetupCurrency(box);
            SetupCountry();
            Load += async (s, e) => await LoadListsAsync();
        }

        private SalePurchaseTypeForm(SalePurchaseType type, string title) : this()
        {
            source = type;
            Text = title;
            ShowSource();
        }

        /// <summary>Новый тип.</summary>
        public static SalePurchaseTypeForm ForNew() => new(new SalePurchaseType(), "Новый тип продажи/покупки");

        /// <summary>Изменение типа.</summary>
        public static SalePurchaseTypeForm ForEdit(SalePurchaseType type) => new(type, "Тип продажи/покупки");

        #region Данные и сохранение

        private void ShowSource()
        {
            txtName.Value = source.Name;
            txtCountryCode.Value = source.Country?.Code2 ?? string.Empty;
            cbCountry.SetSelected(source.Country?.Id ?? 0, source.Country?.Name);
            Show(sbCurrency, source.Currency);
            Show(sbCurrencyMain, source.CurrencyMain);
            Show(sbCurrencySalary, source.CurrencySalary);
            Show(sbCurrencyCross, source.CurrencyCross);

            static void Show(SmartBox box, Currency? currency) => box.SetSelected(currency?.Id ?? 0, currency?.Abbrev);
        }

        private async Task SaveAsync()
        {
            var type = new SalePurchaseType
            {
                Id = source.Id,
                Name = (txtName.Text ?? string.Empty).Trim(),
                Country = new Country { Id = cbCountry.SelectedId },
                Currency = new Currency { Id = sbCurrency.SelectedId },
                CurrencyMain = new Currency { Id = sbCurrencyMain.SelectedId },
                CurrencySalary = new Currency { Id = sbCurrencySalary.SelectedId },
                CurrencyCross = new Currency { Id = sbCurrencyCross.SelectedId }
            };

            string? error =
                type.Name.Length == 0 ? "Укажите наименование типа." :
                type.Country.Id == 0 ? "Выберите страну продажи/покупки." :
                type.Currency.Id == 0 ? "Выберите валюту страны." :
                type.CurrencyMain.Id == 0 ? "Выберите основную валюту." :
                type.CurrencySalary.Id == 0 ? "Выберите валюту выдачи." :
                type.CurrencyCross.Id == 0 ? "Выберите кросс-валюту." : null;
            if (error != null)
            {
                MessageBox.Show(this, error, Text, MessageBoxButtons.OK, MessageBoxIcon.Information);
                return;
            }

            btnOk.Enabled = false;
            try
            {
                using (Utils.Busy(this)) SavedType = await SalePurchaseTypesRepository.SaveAsync(type);
            }
            catch (Exception ex)
            {
                error = ex.Message;
            }
            if (IsDisposed) return;
            btnOk.Enabled = true;

            if (error != null)
            {
                MessageBox.Show(this, error, "Тип не сохранён", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return;
            }
            DialogResult = DialogResult.OK;
            Close();
        }

        #endregion

        #region Страна и валюты

        private SmartBox[] CurrencyBoxes => new[] { sbCurrency, sbCurrencyMain, sbCurrencySalary, sbCurrencyCross };

        /// <summary>Выбор валюты — как в контракте: список с кодом и наименованием, «…» открывает справочник валют.</summary>
        private static void SetupCurrency(SmartBox box)
        {
            box.ValueMember = nameof(Currency.Id);
            box.DisplayMember = nameof(Currency.Abbrev);
            box.Columns.Clear();
            box.AddFixedColumn()
               .AddColumn(nameof(Currency.Abbrev), "Код", 50)
               .AddColumn(nameof(Currency.Name), "Наименование", footer: true);
            box.MinDropDownWidth = 250;
            box.ModalFormFactory = () => new CurrenciesForm { DialogMode = true };
        }

        /// <summary>Выбор страны: в списке и в форме по «…» только страны. Код страны показывается рядом.</summary>
        private void SetupCountry()
        {
            cbCountry.ValueMember = nameof(Country.Id);
            cbCountry.DisplayMember = nameof(Country.Name);
            cbCountry.Columns.Clear();
            cbCountry.AddFixedColumn()
                     .AddColumn(nameof(Country.Code2), "Код", 50)
                     .AddColumn(nameof(Country.Name), "Страна", footer: true);
            cbCountry.MinDropDownWidth = 250;
            cbCountry.ModalSelectedProperty = nameof(LocationsForm.SelectedLocation);
            cbCountry.ModalFormFactory = () => new LocationsForm { DialogMode = true, CountriesOnly = true };
            cbCountry.SelectedValueChanged += (s, e) => ShowCountryCode();
        }

        private void ShowCountryCode() =>
            txtCountryCode.Value = cbCountry.GetSelected<Country>()?.Code2 ?? string.Empty;

        /// <summary>Страны и валюты; список валют читается один раз для всех четырёх полей.</summary>
        private async Task LoadListsAsync()
        {
            string error;
            try
            {
                using (Utils.Busy(this))
                {
                    Task<List<Country>> countriesTask = LocationsRepository.ListAsync(LocationType.LocationCountry);
                    Task<BindingList<Currency>> currenciesTask = CurrencyRepository.GetCurrenciesAsync(false, string.Empty);
                    await Task.WhenAll(countriesTask, currenciesTask);
                    BindingList<Currency> currencies = await currenciesTask;
                    if (IsDisposed) return;

                    cbCountry.ItemsSource = (await countriesTask)
                        .Where(l => l.Type == LocationType.LocationCountry)
                        .OrderBy(l => l.Name)
                        .ToList();
                    ShowCountryCode();
                    AddHidden(currencies);
                    foreach (SmartBox box in CurrencyBoxes) box.ItemsSource = currencies.ToList();
                }
                return;
            }
            catch (Exception ex)
            {
                error = ex.Message;
            }
            if (!IsDisposed) MessageBox.Show(this, error, Text, MessageBoxButtons.OK, MessageBoxIcon.Error);
        }

        /// <summary>Валюты записи, скрытые в справочнике, добавляются в список: иначе выбор в поле пропал бы.</summary>
        private void AddHidden(BindingList<Currency> currencies)
        {
            foreach (Currency? currency in new[] { source.Currency, source.CurrencyMain, source.CurrencySalary, source.CurrencyCross })
                if (currency is { Id: > 0 } && currencies.All(c => c.Id != currency.Id)) currencies.Add(currency);
        }

        #endregion
    }
}
