using GrpcCommonNet.Library.Common;
using GrpcWinForms.Models;
using GrpcWinForms.Objects.SalePurchaseTypes.Mapping;
using GrpcWinForms.Objects.SalePurchaseTypes.Models;
using GrpcWinForms.Objects.SalePurchaseTypes.Repositories;
using GrpcWinForms.Objects.SalePurchaseTypes.Views;
using System.ComponentModel;

namespace GrpcWinForms.Objects.SalePurchaseTypes.Presenters
{
    public class SalePurchaseRatesPresenter
    {
        private readonly ISalePurchaseRatesView _view;
        private int _request;               // номер последнего запроса: ответы на старые отбрасываются

        public SalePurchaseRatesPresenter(ISalePurchaseRatesView view)
        {
            _view = view ?? throw new ArgumentNullException(nameof(view));
        }

        /// <summary>Загрузка и «Обновить»: типы (их валюты могли измениться) и курсы выбранного типа.</summary>
        public async Task LoadAsync()
        {
            string? error = null;
            try
            {
                using (Utils.Busy(_view)) _view.SetTypes(await SalePurchaseTypesRepository.ListAsync());
            }
            catch (Exception ex)
            {
                error = ex.Message;
            }
            if (error != null)
            {
                _view.ShowError("Ошибка при получении типов продаж/покупок: " + error);
                return;
            }
            await RefreshRatesAsync();
        }

        /// <summary>Курсы выбранного типа за период.</summary>
        public async Task RefreshRatesAsync()
        {
            int request = ++_request;
            SalePurchaseType? type = _view.CurrentType;
            _view.ShowType(type);
            if (type?.Id == null)
            {
                _view.Rates = new BindingList<RateRow>();
                return;
            }

            string error;
            try
            {
                List<SalePurchaseRate> rates;
                using (Utils.Busy(_view))
                    rates = await SalePurchaseTypesRepository.ListRatesAsync(type.Id.Value, _view.DateStart, _view.DateEnd);
                if (request != _request) return;             // уже выбран другой тип
                _view.Rates = new BindingList<RateRow>(rates.Select(r => Row(r, type)).ToList());
                return;
            }
            catch (Exception ex)
            {
                error = ex.Message;
            }
            if (request == _request) _view.ShowError("Ошибка при получении курсов: " + error);
        }

        /// <summary>Новые курсы: значения берутся из текущей строки, дата — сегодня.</summary>
        public void New()
        {
            SalePurchaseType? type = _view.CurrentType;
            if (type == null)
            {
                _view.ShowMessage("Выберите тип продажи/покупки.");
                return;
            }
            if (type.CurrenciesUsing.Count == 0)
            {
                _view.ShowMessage("У типа нет используемых валют. Добавьте их в форме «Типы продаж (покупок)».");
                return;
            }
            SalePurchaseRate? saved = _view.EditRate(type, _view.CurrentRate?.Source, true);
            if (saved != null) _view.InsertRate(Row(saved, type));
        }

        /// <summary>Правка текущей записи; проверенная или утверждённая открывается для просмотра.</summary>
        public void Edit()
        {
            SalePurchaseType? type = _view.CurrentType;
            RateRow? row = _view.CurrentRate;
            if (type == null || row == null) return;
            SalePurchaseRate? saved = _view.EditRate(type, row.Source, false);
            if (saved != null) _view.ReplaceRate(row, Row(saved, type));
        }

        public async Task DeleteAsync()
        {
            IReadOnlyList<RateRow> rows = _view.SelectedRates;
            if (rows.Count == 0) return;
            if (!_view.Confirm(rows.Count == 1 ? $"Удалить курсы на {rows[0].Date:dd.MM.yyyy}?" : $"Удалить отмеченные курсы ({rows.Count})?"))
                return;

            string error;
            try
            {
                HashSet<int> undeleted;
                string reasons;
                using (Utils.Busy(_view))
                    (undeleted, reasons) = await SalePurchaseTypesRepository.DeleteRatesAsync(rows.Select(r => r.Id));
                _view.RemoveRates(rows.Where(r => !undeleted.Contains(r.Id)).ToList());
                if (undeleted.Count > 0) _view.ShowMessage("Не удалены:" + Environment.NewLine + reasons);
                return;
            }
            catch (Exception ex)
            {
                error = ex.Message;
            }
            _view.ShowError("Ошибка при удалении: " + error);
        }

        /// <summary>
        /// «Утвердить» (approve) или «Проверить» для отмеченных записей, а без отметок — для текущей;
        /// value = false — снять. Записи, где отметка уже такая, пропускаются: её автор и дата не меняются.
        /// </summary>
        public async Task SetStateAsync(bool approve, bool value)
        {
            SalePurchaseType? type = _view.CurrentType;
            IReadOnlyList<RateRow> selected = _view.SelectedRates;
            if (type == null || selected.Count == 0) return;

            List<RateRow> rows = selected.Where(r => ((approve ? r.Confirmed : r.Checked) != 0) != value).ToList();
            if (rows.Count == 0)
            {
                string state = approve ? (value ? "уже утверждены" : "не утверждены") : (value ? "уже проверены" : "не проверены");
                _view.ShowMessage($"Курсы {state}.");
                return;
            }

            string action = approve ? (value ? "Утвердить" : "Снять утверждение:") : (value ? "Проверить" : "Снять проверку:");
            string what = rows.Count == 1 ? $"курсы на {rows[0].Date:dd.MM.yyyy}" : $"отмеченные курсы ({rows.Count})";
            bool stillLocked = rows.Any(r => (approve ? r.Checked : r.Confirmed) != 0);      // осталась другая отметка
            string note = Environment.NewLine + (value
                ? "Изменить и удалить их будет нельзя."
                : stillLocked
                    ? $"Чтобы изменить курсы, снимите ещё и {(approve ? "проверку" : "утверждение")}."
                    : "Их снова можно будет изменить и удалить.");
            if ((approve || rows.Count > 1) && !_view.Confirm($"{action} {what}?{note}")) return;

            var changed = new List<(RateRow Old, RateRow New)>();
            var errors = new List<string>();
            using (Utils.Busy(_view))
                foreach (RateRow row in rows)
                {
                    try
                    {
                        changed.Add((row, Row(await SalePurchaseTypesRepository.SetRateStateAsync(row.Id, approve, value), type)));
                    }
                    catch (Exception ex)
                    {
                        errors.Add($"{row.Date:dd.MM.yyyy}: {ex.Message}");
                    }
                }
            _view.ReplaceRates(changed);
            if (errors.Count > 0) _view.ShowError("Не выполнено:" + Environment.NewLine + string.Join(Environment.NewLine, errors));
        }

        private static RateRow Row(SalePurchaseRate rate, SalePurchaseType type) =>
            SalePurchaseRateToRateRowMapper.Map(rate, type.CurrenciesUsing);
    }
}
