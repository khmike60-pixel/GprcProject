using C1.Win.FlexGrid;
using C1.Win.Input;
using Google.Protobuf.WellKnownTypes;
using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Proto.Utils;
using GrpcWinForms.Models;
using GrpcWinForms.Objects.SalePurchaseTypes.Repositories;
using System.ComponentModel;

namespace GrpcWinForms.Objects.SalePurchaseTypes.Forms
{
    /// <summary>
    /// Карточка курсов типа продажи/покупки на дату: курсы по каждой используемой валюте, курс выдачи и
    /// коэффициенты. Сохраняет сама: при отказе сервера остаётся открытой.
    /// </summary>
    public partial class SalePurchaseRateForm : Form
    {
        /// <summary>Строка грида: курсы одной валюты.</summary>
        private sealed class RateLine
        {
            public int Id { get; init; }
            public string Code { get; init; } = string.Empty;
            public decimal Rate1 { get; set; }
            public decimal Rate2 { get; set; }
        }

        private readonly SalePurchaseType type = new();
        private readonly int rateId;                         // 0 — новая запись
        private readonly BindingList<RateLine> lines = new();

        /// <summary>Сохранённая запись (после OK).</summary>
        public SalePurchaseRate? SavedRate { get; private set; }

        public SalePurchaseRateForm()
        {
            InitializeComponent();
            if (LicenseManager.UsageMode == LicenseUsageMode.Designtime) return;

            SetupGrid();
            CancelButton = btnCancel;
            btnOk.Click += async (s, e) => await SaveAsync();
            btnCancel.Click += (s, e) => { DialogResult = DialogResult.Cancel; Close(); };
            Load += (s, e) => gridLines.AllowEditing = !ViewOnly;
        }

        private SalePurchaseRateForm(SalePurchaseType type, SalePurchaseRate? rate, bool isNew) : this()
        {
            this.type = type;
            rateId = isNew ? 0 : rate?.Id ?? 0;
            Text = (isNew ? "Новые курсы: " : "Курсы: ") + type.Name;
            ShowRate(rate, isNew);
        }

        /// <summary>Новые курсы на сегодня; значения — из записи template, если она есть.</summary>
        public static SalePurchaseRateForm ForNew(SalePurchaseType type, SalePurchaseRate? template) => new(type, template, true);

        /// <summary>Изменение курсов.</summary>
        public static SalePurchaseRateForm ForEdit(SalePurchaseType type, SalePurchaseRate rate) => new(type, rate, false);

        private void SetupGrid()
        {
            gridLines.Rows.Fixed = 1;
            gridLines.Cols.Count = 4;
            gridLines.Cols.Fixed = 1;
            gridLines.Cols[0].Width = 20;
            Setup(1, nameof(RateLine.Code), "Валюта", 90, typeof(string), false);
            Setup(2, nameof(RateLine.Rate1), "Прайс-лист", 130, typeof(decimal), true);
            Setup(3, nameof(RateLine.Rate2), "Конвертация", 130, typeof(decimal), true);

            void Setup(int index, string name, string caption, int width, System.Type dataType, bool editable)
            {
                Column column = gridLines.Cols[index];
                column.Name = name;
                column.Caption = caption;
                column.Width = width;
                column.DataType = dataType;
                column.AllowEditing = editable;
                column.TextAlignFixed = TextAlignEnum.CenterCenter;
                if (!editable) return;
                column.Format = "N2";
                column.TextAlign = TextAlignEnum.RightCenter;
            }
        }

        private void ShowRate(SalePurchaseRate? rate, bool isNew)
        {
            dtDate.Value = isNew || rate?.Date == null ? DateTime.Today : rate.Date.ToDateTime().ToLocalTime().Date;

            foreach (CurrencyUsing currency in type.CurrenciesUsing)
            {
                CurrencyUsing? pair = rate?.SalePurchaseType?.CurrenciesUsing.FirstOrDefault(c => c.Id == currency.Id);
                lines.Add(new RateLine
                {
                    Id = currency.Id,
                    Code = currency.Code,
                    Rate1 = MyConvert.ToDecimal(pair?.Rate1),
                    Rate2 = MyConvert.ToDecimal(pair?.Rate2)
                });
            }
            gridLines.BindList(lines);

            txtComment.Value = isNew ? string.Empty : rate?.Comment ?? string.Empty;
            if (rate == null) return;                        // без образца поля пустые
            numSalaryRate.Value = MyConvert.ToDecimal(rate.SalaryRate);
            numBankRes.Value = MyConvert.ToDecimal(rate.BankToCashRes);
            numBankNonres.Value = MyConvert.ToDecimal(rate.BankToCashNonres);
            numCashBank.Value = MyConvert.ToDecimal(rate.CashToBank);
            numVat.Value = MyConvert.ToDecimal(rate.Vat);
            numOnCost.Value = MyConvert.ToDecimal(rate.OnCost);
            numMaxProfit.Value = MyConvert.ToDecimal(rate.MaxProfit);
        }

        /// <summary>Число из поля; null — поле пустое.</summary>
        private static decimal? Number(C1NumericEdit box) =>
            box.Value is null or DBNull || string.IsNullOrWhiteSpace(box.Text) ? null : Convert.ToDecimal(box.Value);

        private string? FindError()
        {
            if (dtDate.Value is null or DBNull) return "Укажите дату.";
            RateLine? empty = lines.FirstOrDefault(l => l.Rate1 <= 0 || l.Rate2 <= 0);
            if (empty != null) return $"{empty.Code}: укажите оба курса — прайс-листа и конвертации.";
            if (Number(numSalaryRate) is not > 0) return "Укажите курс выдачи.";

            foreach ((C1NumericEdit box, string title) in new[]
            {
                (numBankRes, "Безнал. в нал. (резидент)"), (numBankNonres, "Безнал. в нал. (нерезидент)"),
                (numCashBank, "Нал. в безнал."), (numVat, "НДС"), (numOnCost, "Накладные расходы"), (numMaxProfit, "Рентабельность")
            })
                if (Number(box) is not (>= 0 and <= 999.99m)) return $"{title}: укажите значение от 0 до 999,99.";
            return null;
        }

        private async Task SaveAsync()
        {
            gridLines.FinishEditing();
            string? error = FindError();
            if (error != null)
            {
                MessageBox.Show(this, error, Text, MessageBoxButtons.OK, MessageBoxIcon.Information);
                return;
            }

            var rate = new SalePurchaseRate
            {
                SalePurchaseType = new SalePurchaseType { Id = type.Id },
                Date = Convert.ToDateTime(dtDate.Value).Date.ToUniversalTime().ToTimestamp(),
                SalaryRate = MyConvert.ToDecimalValue(Number(numSalaryRate)),
                BankToCashRes = MyConvert.ToDecimalValue(Number(numBankRes)),
                BankToCashNonres = MyConvert.ToDecimalValue(Number(numBankNonres)),
                CashToBank = MyConvert.ToDecimalValue(Number(numCashBank)),
                Vat = MyConvert.ToDecimalValue(Number(numVat)),
                OnCost = MyConvert.ToDecimalValue(Number(numOnCost)),
                MaxProfit = MyConvert.ToDecimalValue(Number(numMaxProfit)),
                Comment = (txtComment.Text ?? string.Empty).Trim()
            };
            if (rateId > 0) rate.Id = rateId;
            rate.SalePurchaseType.CurrenciesUsing.AddRange(lines.Select(l => new CurrencyUsing
            {
                Id = l.Id,
                Rate1 = MyConvert.ToDecimalValue(l.Rate1),
                Rate2 = MyConvert.ToDecimalValue(l.Rate2)
            }));

            btnOk.Enabled = false;
            try
            {
                using (Utils.Busy(this)) SavedRate = await SalePurchaseTypesRepository.SaveRateAsync(rate);
            }
            catch (Exception ex)
            {
                error = ex.Message;
            }
            if (IsDisposed) return;
            btnOk.Enabled = true;

            if (error != null)
            {
                MessageBox.Show(this, error, "Курсы не сохранены", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return;
            }
            DialogResult = DialogResult.OK;
            Close();
        }
    }
}
