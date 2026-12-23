using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.Location;
using GrpcWinForms.GrpcUtils;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace GrpcWinForms.Objects.Locations.Repositories
{
    public class LocationsRepository
    {
        public LocationsRepository() { }
        public static async Task<List<Location>> RefreshLocation(LocationType type, string text)
        {
            try
            {
                List<Location> locations = new List<Location>();
                ListLocationRequest request = new ListLocationRequest()
                {
                    Type = type,
                    Name = text
                };

                ListLocationResponse response = await GrpcRetry.CallAsync(() =>
                    GrpcClients.GrpcClients.Location.GetListLocationAsync(request).ResponseAsync);
                locations.AddRange(response.Locations);
                return locations;
            }
            catch (Exception ex)
            {
                MessageBox.Show(String.Join(Environment.NewLine,
                    "Ошибка при получении  данных"), "Ошибка",
                    MessageBoxButtons.OK, MessageBoxIcon.Error);
            }
            return new List<Location>();
        }

        public static async Task<Location> UpdateLocation(Location location)
        {
            try
            {
                UpdateLocationRequest request = new UpdateLocationRequest() { Location = location };
                LocationResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Location.UpdateLocationAsync(request).ResponseAsync);

                if (response == null || response.Result.Status != Status.Ok) return new Location();
                return response.Location;
            }
            catch (Exception ex)
            {
                MessageBox.Show(String.Join(Environment.NewLine,
                    "Ошибка при получении  данных"), "Ошибка",
                    MessageBoxButtons.OK, MessageBoxIcon.Error);
                return new Location();
            }

        }

        #region Методы с ошибкой исключением (формы «Страны, регионы и города», «Склады и места хранения»)

        /// <summary>
        /// Места нужного типа для дерева (вместе с предками). name — отбор по наименованию;
        /// nodeId > 0 — только этот узел и вложенные в него. Пустой список — не ошибка.
        /// </summary>
        public static async Task<List<Location>> ListAsync(LocationType type, string? name = null, int nodeId = 0)
        {
            var request = new ListLocationRequest { Type = type, Name = name ?? string.Empty };
            if (nodeId > 0) request.Location = new Location { Id = nodeId };

            ListLocationResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Location.GetListLocationAsync(request).ResponseAsync);
            if (response.Result != null && response.Result.Status == Status.NotFound)
                return new List<Location>();
            CheckResult(response.Result, "сервер не вернул список мест расположения");
            return response.Locations.ToList();
        }

        /// <summary>Создание места: родитель, тип, наименование, данные, краткое обозначение.</summary>
        public static async Task<Location> CreateAsync(Location location)
        {
            var request = new CreateLocationRequest { Location = location };
            LocationResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Location.CreateLocationAsync(request).ResponseAsync);
            CheckResult(response.Result, "место расположения не создано");
            return response.Location;
        }

        /// <summary>
        /// Изменение места: ParentId (0 — не менять), наименование, данные и краткое обозначение
        /// (пусто — не менять).
        /// </summary>
        public static async Task<Location> SaveAsync(Location location)
        {
            var request = new UpdateLocationRequest { Location = location };
            LocationResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Location.UpdateLocationAsync(request).ResponseAsync);
            CheckResult(response.Result, "место расположения не изменено");
            return response.Location;
        }

        /// <summary>
        /// Удаление по списку. Не удаляются места с вложенными (не из списка) и места, на которые есть ссылки.
        /// </summary>
        /// <returns>Id неудалённых мест.</returns>
        public static async Task<List<int>> DeleteAsync(IEnumerable<int> ids)
        {
            var request = new DeleteLocationRequest();
            request.Ids.AddRange(ids);
            UndeletedLocationResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Location.DeleteLocationAsync(request).ResponseAsync);
            CheckResult(response.Result, "места расположения не удалены");
            return response.Undeleted.ToList();
        }

        private static void CheckResult(Result? result, string defaultMessage)
        {
            if (result != null && result.Status == Status.Ok) return;
            string message = result?.Message ?? string.Empty;
            // Сервер добавляет «Ошибка в XxxAsync: » — пользователю нужен только текст ошибки
            message = System.Text.RegularExpressions.Regex.Replace(message, @"^Ошибка в \w+:\s*", string.Empty);
            throw new InvalidOperationException(string.IsNullOrWhiteSpace(message) ? defaultMessage : message);
        }

        #endregion
    }
}
