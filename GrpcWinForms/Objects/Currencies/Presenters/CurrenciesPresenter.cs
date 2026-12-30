using Google.Protobuf.WellKnownTypes;
using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.Currency;
using GrpcWinForms.GrpcUtils;
using GrpcWinForms.Models;
using GrpcWinForms.Objects.Currencies.Repositories;
using GrpcWinForms.Objects.Currencies.Views.Interfaces;
using Newtonsoft.Json.Linq;
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace GrpcWinForms.Objects.Currencies.Presenters
{
    public class CurrenciesPresenter
    {
        private readonly ICurrenciesView _view;

        public CurrenciesPresenter(ICurrenciesView view)
        {
            _view = view ?? throw new ArgumentNullException(nameof(view));
        }

        public async Task RefreshAsync()
        {
            try
            {
                _view.SetBusy(true);

                BindingList<Currency> currencies = await CurrencyRepository.GetCurrenciesAsync(_view.IncludeInvisible, _view.CurrencyAbbrev ?? string.Empty);
                _view.Currencies = currencies;
            }
            catch (Exception ex)
            {
                _view.ShowMessage("Ошибка при получении данных: " + ex.Message, "Ошибка");
            }
            finally { _view.SetBusy(false); }
        }

        public async Task NewAsync()
        {
            using (var form = new GrpcWinForms.Objects.Currencies.Views.CurrencyForm())
            {
                form.IsNew = true;
                form.Currency = new Currency();

                if (_view.ShowCurrencyDialog(form) == DialogResult.OK)
                {
                    try
                    {
                        _view.SetBusy(true);
                        Currency currency = await CurrencyRepository.CreateCurrencyAsync(form.Currency);
                        // Вставляем в существующий BindingList, если он есть
                        if (_view.Currencies != null)
                        {
                            int insertIndex = Math.Max(0, _view.CurrentIndex);
                            _view.Currencies.Insert(insertIndex, currency);
                        }
                        else
                        {
                            await RefreshAsync();
                        }

                    }
                    catch (Exception ex)
                    {
                        _view.ShowMessage("Ошибка при создании: " + ex.Message, "Ошибка");
                    }
                    finally { _view.SetBusy(false); };
                }
            }
        }

        public async Task EditAsync()
        {
            int index = _view.CurrentIndex;
            if (_view.Currencies == null || index < 0) return;

            var existing = _view.Currencies[index];
            using (var form = new GrpcWinForms.Objects.Currencies.Views.CurrencyForm())
            {
                form.IsNew = false;
                form.Currency = existing;

                if (_view.ShowCurrencyDialog(form) == DialogResult.OK)
                {
                    try
                    {
                        _view.SetBusy(true);
                        _view.Currencies[index] =
                            await CurrencyRepository.UpdateCurrencyAsync(form.Currency);


                        //var request = new UpdateCurrencyRequest { Currency = form.Currency };
                        //CurrencyResponse response = await GrpcRetry.CallAsync(() =>
                        //    GrpcClients.GrpcClients.Currency.UpdateCurrencyAsync(request).ResponseAsync
                        //);

                        //if (response.Result.Status != Status.Ok || response.Currency == null)
                        //{
                        //    _view.ShowMessage("Изменить данные не удалось.", "Ошибка");
                        //    return;
                        //}

                        //_view.Currencies[_view.RowSel - 1] = response.Currency;
                    }
                    catch (Exception ex)
                    {
                        _view.ShowMessage("Ошибка при обновлении: " + ex.Message, "Ошибка");
                    }
                    finally { _view.SetBusy(false); }
                    }
            }
        }

        public async Task DeleteAsync()
        {
            try
            {
                _view.SetBusy(true);
                if (_view.SelectedRows == null || _view.SelectedRows.Count == 0)
                {
                    int index = _view.CurrentIndex;
                    if (index < 0) return;

                    var dr = MessageBox.Show("Удалить текущую строку данных?", "Удаление", MessageBoxButtons.OKCancel);
                    if (dr != DialogResult.OK) return;

                    int id = Convert.ToInt32(_view.Currencies[index].Id);
                    bool deletedOk = await CurrencyRepository.DeleteCurrencyAsync(id);
                    if (deletedOk)
                    {
                        _view.Currencies.RemoveAt(index);
                    }
                    else
                    {
                        _view.ShowMessage("Ошибка при удалении.", "Ошибка");
                    }
                }
                else
                {
                    var dr = MessageBox.Show($"Вы отметили {_view.SelectedRows.Count} строк.\nУдалить отмеченные строки?", "Удаление", MessageBoxButtons.OKCancel);
                    if (dr != DialogResult.OK) return;

                    List<Currency> marked = new(_view.CheckedCurrencies);
                    List<int> ids = marked.ConvertAll(c => Convert.ToInt32(c.Id));

                    List<int> undeletedIds = await CurrencyRepository.DeleteCurrenciesAsync(ids);

                    // Удаляем из списка только успешно удалённые; остальные остаются помеченными
                    foreach (Currency currency in marked)
                        if (!undeletedIds.Contains(Convert.ToInt32(currency.Id)))
                            _view.Currencies.Remove(currency);

                    if (undeletedIds.Count > 0)
                    {
                        _view.ShowMessage("Данные, которые не удалось удалить, остались помеченными.", "Информация");
                    }

                }
            }
            catch (Exception ex)
            {
                _view.ShowMessage("Ошибка при удалении: " + ex.Message, "Ошибка");
            }
            finally { _view.SetBusy(false); }
        }

        public void OnItemDoubleClicked()
        {
            if (!_view.DialogMode) return;
            int index = _view.CurrentIndex;
            if (index < 0) return;

            var selected = _view.Currencies[index];
            _view.CloseWithResult(selected);
        }
    }
}