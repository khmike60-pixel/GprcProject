using Google.Protobuf.WellKnownTypes;
using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.SalePurchaseType;
using GrpcWinForms.GrpcUtils;

namespace GrpcWinForms.Objects.SalePurchaseTypes.Repositories
{
    /// <summary>Типы продаж/покупок. Ошибка сервера — исключение с его текстом.</summary>
    public static class SalePurchaseTypesRepository
    {
        public static async Task<List<SalePurchaseType>> ListAsync()
        {
            ListSalePurchaseTypeResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.SalePurchaseType.ListSalePurchaseTypeAsync(new ListSalePurchaseTypeRequest()).ResponseAsync);
            Check(response.Result, "сервер не вернул список типов");
            return response.SalePurchaseTypes.ToList();
        }

        /// <summary>Создание (Id не задан) или изменение. Возвращает запись из БД.</summary>
        public static async Task<SalePurchaseType> SaveAsync(SalePurchaseType type)
        {
            SalePurchaseTypeResponse response = type.Id is > 0
                ? await GrpcRetry.CallAsync(() => GrpcClients.GrpcClients.SalePurchaseType
                    .UpdateSalePurchaseTypeAsync(new UpdateSalePurchaseTypeRequest { SalePurchaseType = type }).ResponseAsync)
                : await GrpcRetry.CallAsync(() => GrpcClients.GrpcClients.SalePurchaseType
                    .CreateSalePurchaseTypeAsync(new CreateSalePurchaseTypeRequest { SalePurchaseType = type }).ResponseAsync);
            Check(response.Result, "тип не сохранён");
            return response.SalePurchaseType;
        }

        /// <summary>Используемые валюты типа — список целиком, по порядку. Возвращает запись из БД.</summary>
        public static async Task<SalePurchaseType> SaveCurrenciesAsync(int typeId, IEnumerable<int> currencyIds)
        {
            var type = new SalePurchaseType { Id = typeId };
            type.CurrenciesUsing.AddRange(currencyIds.Select(id => new CurrencyUsing { Id = id }));
            var request = new UpdateSalePurchaseTypeRequest
            {
                SalePurchaseType = type,
                FieldMask = new FieldMask { Paths = { "currencies_using" } }
            };
            SalePurchaseTypeResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.SalePurchaseType.UpdateSalePurchaseTypeAsync(request).ResponseAsync);
            Check(response.Result, "список валют не сохранён");
            return response.SalePurchaseType;
        }

        /// <summary>Ставит или снимает отметку типа: утверждение (approve) или проверку. Возвращает запись из БД.</summary>
        public static async Task<SalePurchaseType> SetStateAsync(int id, bool approve, bool value)
        {
            var request = new UpdateSalePurchaseTypeRequest
            {
                SalePurchaseType = approve ? new SalePurchaseType { Id = id, Confirmed = value } : new SalePurchaseType { Id = id, Checked = value },
                FieldMask = new FieldMask { Paths = { approve ? "confirmed" : "checked" } }
            };
            SalePurchaseTypeResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.SalePurchaseType.UpdateSalePurchaseTypeAsync(request).ResponseAsync);
            Check(response.Result, "отметка не сохранена");
            return response.SalePurchaseType;
        }

        public static async Task<SalePurchaseType> GetAsync(int id)
        {
            SalePurchaseTypeResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.SalePurchaseType.GetSalePurchaseTypeAsync(new SalePurchaseTypeRequest { Id = id }).ResponseAsync);
            Check(response.Result, "тип не найден");
            return response.SalePurchaseType;
        }

        #region Курсы

        /// <summary>Курсы типа за период (границы — местное время), новые сверху.</summary>
        public static async Task<List<SalePurchaseRate>> ListRatesAsync(int typeId, DateTime from, DateTime to)
        {
            var request = new ListSalePurchaseRateRequest
            {
                SalePurchaseType = new SalePurchaseType { Id = typeId },
                DateStart = from.ToUniversalTime().ToTimestamp(),
                DateEnd = to.ToUniversalTime().ToTimestamp()
            };
            ListSalePurchaseRateResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.SalePurchaseType.ListSalePurchaseRateAsync(request).ResponseAsync);
            Check(response.Result, "сервер не вернул курсы");
            return response.Rates.ToList();
        }

        /// <summary>Создание (Id не задан) или изменение курсов. Возвращает запись из БД.</summary>
        public static async Task<SalePurchaseRate> SaveRateAsync(SalePurchaseRate rate)
        {
            SalePurchaseRateResponse response = rate.Id is > 0
                ? await GrpcRetry.CallAsync(() => GrpcClients.GrpcClients.SalePurchaseType
                    .UpdateSalePurchaseRateAsync(new UpdateSalePurchaseRateRequest { Rate = rate }).ResponseAsync)
                : await GrpcRetry.CallAsync(() => GrpcClients.GrpcClients.SalePurchaseType
                    .CreateSalePurchaseRateAsync(new CreateSalePurchaseRateRequest { Rate = rate }).ResponseAsync);
            Check(response.Result, "курсы не сохранены");
            return response.Rate;
        }

        /// <summary>Ставит или снимает отметку: утверждение (approve) или проверку. Возвращает запись из БД.</summary>
        public static async Task<SalePurchaseRate> SetRateStateAsync(int id, bool approve, bool value)
        {
            var request = new UpdateSalePurchaseRateRequest
            {
                Rate = approve ? new SalePurchaseRate { Id = id, Confirmed = value } : new SalePurchaseRate { Id = id, Checked = value },
                FieldMask = new FieldMask { Paths = { approve ? "confirmed" : "checked" } }
            };
            SalePurchaseRateResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.SalePurchaseType.UpdateSalePurchaseRateAsync(request).ResponseAsync);
            Check(response.Result, "отметка не изменена");
            return response.Rate;
        }

        /// <summary>Удаление. Возвращает Id неудалённых и причины отказа.</summary>
        public static async Task<(HashSet<int> Undeleted, string Reasons)> DeleteRatesAsync(IEnumerable<int> ids)
        {
            var request = new DeleteSalePurchaseRateRequest();
            request.Ids.AddRange(ids);
            UndeletedSalePurchaseRateResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.SalePurchaseType.DeleteSalePurchaseRateAsync(request).ResponseAsync);
            Check(response.Result, "курсы не удалены");
            return (response.UndeletedIds.ToHashSet(), response.Result.Message);
        }

        #endregion

        private static void Check(Result? result, string defaultMessage)
        {
            if (result != null && result.Status == GrpcCommonNet.Library.Common.Status.Ok) return;
            throw new InvalidOperationException(string.IsNullOrWhiteSpace(result?.Message) ? defaultMessage : result.Message);
        }
    }
}
