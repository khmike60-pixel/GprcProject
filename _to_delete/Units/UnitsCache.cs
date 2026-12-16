using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.Unit;
using GrpcWinForms.GrpcUtils;

namespace GrpcWinForms.Objects.Units
{
    /// <summary>
    /// Справочник единиц измерения, загруженный один раз за сеанс (для показа Ед.изм. по UnitId).
    /// </summary>
    public static class UnitsCache
    {
        private static Dictionary<int, Unit>? _units;
        private static Task<Dictionary<int, Unit>>? _loading;

        /// <summary>Все единицы измерения (вместе с архивными) по Id.</summary>
        public static Task<Dictionary<int, Unit>> GetAsync()
        {
            if (_units != null) return Task.FromResult(_units);
            return _loading ??= LoadAsync();
        }

        /// <summary>Единица по Id; null — не найдена или 0.</summary>
        public static async Task<Unit?> FindAsync(long id)
        {
            if (id <= 0) return null;
            var units = await GetAsync();
            return units.TryGetValue((int)id, out Unit? unit) ? unit : null;
        }

        private static async Task<Dictionary<int, Unit>> LoadAsync()
        {
            try
            {
                var request = new ListUnitRequest { Short = string.Empty, IsArchive = true };
                ListUnitResponse response = await GrpcRetry.CallAsync(() =>
                    GrpcClients.GrpcClients.Unit.GetListUnitAsync(request).ResponseAsync);
                _units = response.Units.GroupBy(u => u.Id).ToDictionary(g => g.Key, g => g.First());
                return _units;
            }
            finally
            {
                _loading = null;      // при ошибке следующий вызов попробует снова
            }
        }
    }
}
