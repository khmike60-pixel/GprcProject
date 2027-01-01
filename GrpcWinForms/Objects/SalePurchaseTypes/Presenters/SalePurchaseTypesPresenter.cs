using GrpcCommonNet.Library.Common;
using GrpcWinForms.Models;
using GrpcWinForms.Objects.SalePurchaseTypes.Repositories;
using GrpcWinForms.Objects.SalePurchaseTypes.Views;
using System.ComponentModel;

namespace GrpcWinForms.Objects.SalePurchaseTypes.Presenters
{
    public class SalePurchaseTypesPresenter
    {
        private readonly ISalePurchaseTypesView _view;

        public SalePurchaseTypesPresenter(ISalePurchaseTypesView view)
        {
            _view = view ?? throw new ArgumentNullException(nameof(view));
        }

        public async Task RefreshAsync()
        {
            string error;
            try
            {
                using (Utils.Busy(_view))
                    _view.SalePurchaseTypes = new BindingList<SalePurchaseType>(await SalePurchaseTypesRepository.ListAsync());
                ShowCurrencies();
                return;
            }
            catch (Exception ex)
            {
                error = ex.Message;
            }
            _view.ShowError("Ошибка при получении данных: " + error);
        }

        /// <summary>Используемые валюты текущего типа — в правом гриде.</summary>
        public void ShowCurrencies() =>
            _view.Currencies = new BindingList<CurrencyUsing>(_view.CurrentType?.CurrenciesUsing.ToList() ?? new List<CurrencyUsing>());

        /// <summary>Новый тип — строка перед текущей.</summary>
        public void New()
        {
            SalePurchaseType? saved = _view.EditType(null);
            if (saved != null) _view.InsertType(saved);
        }

        /// <summary>
        /// Правка текущего типа: в списке обновляется только его строка. Проверенный или утверждённый
        /// открывается для просмотра.
        /// </summary>
        public void Edit()
        {
            SalePurchaseType? type = _view.CurrentType;
            if (type == null) return;
            SalePurchaseType? saved = _view.EditType(type);
            if (saved != null) _view.ReplaceType(type, saved);
        }

        /// <summary>
        /// «Утвердить» (approve) или «Проверить» для отмеченных типов, а без отметок — для текущего;
        /// value = false — снять. Типы, где отметка уже такая, пропускаются: её автор и дата не меняются.
        /// </summary>
        public async Task SetStateAsync(bool approve, bool value)
        {
            IReadOnlyList<SalePurchaseType> selected = _view.SelectedTypes;
            if (selected.Count == 0) return;

            List<SalePurchaseType> types = selected.Where(t => (approve ? t.Confirmed : t.Checked) != value).ToList();
            if (types.Count == 0)
            {
                string state = approve ? (value ? "уже утверждены" : "не утверждены") : (value ? "уже проверены" : "не проверены");
                _view.ShowMessage($"Типы {state}.");
                return;
            }

            string action = approve ? (value ? "Утвердить" : "Снять утверждение:") : (value ? "Проверить" : "Снять проверку:");
            string what = types.Count == 1 ? $"тип «{types[0].Name}»" : $"отмеченные типы ({types.Count})";
            bool stillLocked = types.Any(t => approve ? t.Checked : t.Confirmed);      // осталась другая отметка
            string note = Environment.NewLine + (value
                ? "Изменить тип и список его валют будет нельзя. Курсы вводятся как обычно."
                : stillLocked
                    ? $"Чтобы изменить тип, снимите ещё и {(approve ? "проверку" : "утверждение")}."
                    : "Тип и список его валют снова можно будет изменить.");
            if ((approve || types.Count > 1) && !_view.Confirm($"{action} {what}?{note}")) return;

            var changed = new List<(SalePurchaseType Old, SalePurchaseType New)>();
            var errors = new List<string>();
            using (Utils.Busy(_view))
                foreach (SalePurchaseType type in types)
                {
                    try
                    {
                        changed.Add((type, await SalePurchaseTypesRepository.SetStateAsync(type.Id ?? 0, approve, value)));
                    }
                    catch (Exception ex)
                    {
                        errors.Add($"{type.Name}: {ex.Message}");
                    }
                }
            _view.ReplaceTypes(changed);
            if (errors.Count > 0) _view.ShowError("Не выполнено:" + Environment.NewLine + string.Join(Environment.NewLine, errors));
        }

        #region Используемые валюты

        /// <summary>Новая валюта добавляется в конец: курсы записываются по порядку валют.</summary>
        public async Task AddCurrencyAsync()
        {
            SalePurchaseType? type = _view.CurrentType;
            if (type == null) return;
            Currency? currency = _view.ChooseCurrency();
            if (currency == null) return;
            if (type.CurrenciesUsing.Any(c => c.Id == currency.Id))
            {
                _view.ShowError($"Валюта {currency.Abbrev} уже есть в списке.");
                return;
            }

            if (!await SaveCurrenciesAsync(type, type.CurrenciesUsing.Select(c => c.Id).Append(currency.Id))) return;
            CurrencyUsing? added = type.CurrenciesUsing.LastOrDefault(c => c.Id == currency.Id);
            if (added != null && ReferenceEquals(type, _view.CurrentType)) _view.AppendCurrency(added);
        }

        public async Task DeleteCurrenciesAsync()
        {
            SalePurchaseType? type = _view.CurrentType;
            IReadOnlyList<CurrencyUsing> removed = _view.SelectedCurrencies;
            if (type == null || removed.Count == 0) return;
            if (!_view.Confirm($"Убрать из используемых валют: {string.Join(", ", removed.Select(c => c.Code))}?")) return;

            HashSet<int> ids = removed.Select(c => c.Id).ToHashSet();
            if (!await SaveCurrenciesAsync(type, type.CurrenciesUsing.Select(c => c.Id).Where(id => !ids.Contains(id)))) return;
            if (ReferenceEquals(type, _view.CurrentType)) _view.RemoveCurrencies(removed);
        }

        /// <summary>Перечитывает валюты текущего типа.</summary>
        public async Task RefreshCurrenciesAsync()
        {
            SalePurchaseType? type = _view.CurrentType;
            if (type?.Id == null) return;
            if (!await RunAsync(type, () => SalePurchaseTypesRepository.GetAsync(type.Id.Value))) return;
            if (ReferenceEquals(type, _view.CurrentType)) ShowCurrencies();
        }

        private Task<bool> SaveCurrenciesAsync(SalePurchaseType type, IEnumerable<int> ids) =>
            RunAsync(type, () => SalePurchaseTypesRepository.SaveCurrenciesAsync(type.Id ?? 0, ids.ToList()));

        /// <summary>Вызов сервера; валюты из ответа переносятся в запись списка типов.</summary>
        private async Task<bool> RunAsync(SalePurchaseType type, Func<Task<SalePurchaseType>> call)
        {
            string error;
            try
            {
                SalePurchaseType saved;
                using (Utils.Busy(_view)) saved = await call();
                type.CurrenciesUsing.Clear();
                type.CurrenciesUsing.AddRange(saved.CurrenciesUsing);
                return true;
            }
            catch (Exception ex)
            {
                error = ex.Message;
            }
            _view.ShowError(error);
            return false;
        }

        #endregion
    }
}
