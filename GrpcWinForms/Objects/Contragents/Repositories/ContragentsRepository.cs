using Google.Protobuf.WellKnownTypes;
using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.Contragent;
using GrpcWinForms.GrpcUtils;
using GrpcWinForms.Objects.Locations.Repositories;

namespace GrpcWinForms.Objects.Contragents.Repositories
{
    /// <summary>Контрагенты: чтение, создание, изменение, удаление. Ошибка сервера — исключение с его текстом.</summary>
    public static class ContragentsRepository
    {
        private static List<Location>? countries;

        /// <summary>Контрагент со всеми данными юрлица или физлица.</summary>
        public static async Task<Contragent> GetAsync(int id)
        {
            ContragentResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Contragent.GetContragentAsync(new ContragentRequest { Id = id }).ResponseAsync);
            Check(response.Result, "контрагент не найден");
            return response.Contragent;
        }

        public static async Task<Contragent> CreateAsync(Contragent contragent)
        {
            ContragentResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Contragent.CreateContragentAsync(new CreateContragentRequest { Contragent = contragent }).ResponseAsync);
            Check(response.Result, "контрагент не создан");
            return response.Contragent;
        }

        /// <summary>Изменение только указанных полей; возвращает контрагента из БД.</summary>
        public static async Task<Contragent> UpdateAsync(Contragent contragent, IEnumerable<string> fields)
        {
            var request = new UpdateContragentRequest { Contragent = contragent, FieldMask = new FieldMask() };
            request.FieldMask.Paths.AddRange(fields);
            ContragentResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Contragent.UpdateContragentAsync(request).ResponseAsync);
            Check(response.Result, "контрагент не изменён");
            return response.Contragent;
        }

        /// <summary>Удаление; возвращает не удалённых с причиной (где контрагент используется).</summary>
        public static async Task<List<UndeletedItem>> DeleteAsync(IEnumerable<int> ids)
        {
            var request = new DeleteIdsContragentRequest();
            request.Ids.AddRange(ids);
            UndeletedIdsContragentResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Contragent.DeleteIdsContragentAsync(request).ResponseAsync);
            Check(response.Result, "контрагенты не удалены");
            return response.Undeleted.ToList();
        }

        /// <summary>Физлица для выбора: краткое имя и ПИНФЛ.</summary>
        public static async Task<List<Contragent>> ListPersonsAsync()
        {
            var request = new ContragentFilterRequest { TypeFilter = ContragentTypeFilter.PersonFilter };
            ListContragentResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Contragent.ShortListContragentAsync(request).ResponseAsync);
            if (response.Result?.Status == Status.NotFound) return new List<Contragent>();
            Check(response.Result, "сервер не вернул список физлиц");
            return response.Contragents.ToList();
        }

        /// <summary>Страны (читаются один раз за сеанс).</summary>
        public static async Task<List<Location>> ListCountriesAsync() =>
            countries ??= (await LocationsRepository.ListAsync(LocationType.LocationCountry))
                .Where(l => l.Type == LocationType.LocationCountry)
                .OrderBy(l => l.Name).ToList();

        private static void Check(Result? result, string message)
        {
            if (result != null && result.Status == Status.Ok) return;
            throw new InvalidOperationException(string.IsNullOrWhiteSpace(result?.Message) ? "Ошибка: " + message : result.Message);
        }
    }
}
