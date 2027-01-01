using Google.Protobuf.WellKnownTypes;
using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Proto.Utils;
using GrpcWinForms.Objects.SalePurchaseTypes.Models;

namespace GrpcWinForms.Objects.SalePurchaseTypes.Mapping
{
    internal static class SalePurchaseRateToRateRowMapper
    {
        /// <summary>Строка списка. Курсы раскладываются по валютам типа: порядок колонок — порядок currencies.</summary>
        public static RateRow Map(SalePurchaseRate rate, IReadOnlyList<CurrencyUsing> currencies)
        {
            var row = new RateRow
            {
                Source = rate,
                Id = rate.Id ?? 0,
                Date = Local(rate.Date) ?? default,
                CBRate = MyConvert.ToDecimal(rate.RateCb),
                SalaryRate = MyConvert.ToDecimal(rate.SalaryRate),
                BankToCashRes = MyConvert.ToDecimal(rate.BankToCashRes),
                BankToCashNonres = MyConvert.ToDecimal(rate.BankToCashNonres),
                CashToBank = MyConvert.ToDecimal(rate.CashToBank),
                Vat = MyConvert.ToDecimal(rate.Vat),
                OnCost = MyConvert.ToDecimal(rate.OnCost),
                MaxProfit = MyConvert.ToDecimal(rate.MaxProfit),
                Comment = rate.Comment,

                Checked = rate.Checked ? 1 : 0,
                CheckDate = Local(rate.MetaData?.CheckedAt),
                CheckName = rate.MetaData?.CheckedBy ?? string.Empty,
                CheckUserName = rate.MetaData?.CheckedName ?? string.Empty,
                CheckerId = rate.MetaData?.CheckedUserid,
                Confirmed = rate.Confirmed ? 1 : 0,
                ConfDate = Local(rate.MetaData?.ConfirmedAt),
                ConfName = rate.MetaData?.ConfirmedBy ?? string.Empty,
                ConfUserName = rate.MetaData?.ConfirmedName ?? string.Empty,
                ConfirmerId = rate.MetaData?.ConfirmedUserid
            };

            for (int i = 0; i < Math.Min(currencies.Count, RateRow.MaxPairs); i++)
            {
                CurrencyUsing? pair = rate.SalePurchaseType?.CurrenciesUsing.FirstOrDefault(c => c.Id == currencies[i].Id);
                row.SetPair(i, MyConvert.ToDecimal(pair?.Rate1), MyConvert.ToDecimal(pair?.Rate2));
            }
            return row;
        }

        private static DateTime? Local(Timestamp? value) => value?.ToDateTime().ToLocalTime();
    }
}
