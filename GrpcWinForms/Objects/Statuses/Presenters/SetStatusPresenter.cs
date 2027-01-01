using GrpcWinForms.Models;
using GrpcWinForms.Objects.Statuses.Models;
using GrpcWinForms.Objects.Statuses.Views;

namespace GrpcWinForms.Objects.Statuses.Presenters
{
    /// <summary>
    /// Логика формы статусов. Вид документа скрыт за IStatusSource, правила строк — в StatusFormModel.
    /// Пользователь снимает отметку текущего статуса (возврат назад) или отмечает статус впереди —
    /// один переход; при необходимости меняет его дату и причину. OK записывает переход, Cancel — без изменений.
    /// </summary>
    public sealed class SetStatusPresenter
    {
        private readonly ISetStatusView view;
        private readonly IStatusSource source;
        private StatusFormModel? model;
        private bool busy;

        public SetStatusPresenter(ISetStatusView view, IStatusSource source)
        {
            this.view = view ?? throw new ArgumentNullException(nameof(view));
            this.source = source ?? throw new ArgumentNullException(nameof(source));

            this.view.ViewLoaded += OnViewLoaded;
            this.view.OkClicked += OnOkClicked;
            this.view.CancelClicked += (s, e) => this.view.CloseWithResult(DialogResult.Cancel);
            this.view.StatusCheckChanged += (s, e) => { model?.Toggle(e.StatusId, e.Checked); Show(); };
            this.view.StatusDateChanged += (s, e) =>
            {
                if (model != null && model.Selected == e.StatusId && e.Date is DateTime d) model.SetSelectedDate(d);
                Show();
            };
        }

        // async void обработчики: исключение закрыло бы приложение, поэтому перехватываем и показываем
        private async void OnViewLoaded(object? sender, EventArgs e)
        {
            view.DocumentKind = source.DocumentKind + ":";
            view.DocumentNumberDate = source.DocumentNumberDate;
            view.OkEnabled = false;
            view.ReasonEnabled = false;

            busy = true;
            Utils.SetBusy(true, view);
            try
            {
                model = new StatusFormModel(await source.LoadAsync(), MainClass.User?.UserSymbol ?? string.Empty);
                Show();
            }
            catch (Exception ex)
            {
                Utils.SetBusy(false, view);
                view.ShowMessage("Ошибка при загрузке статусов: " + ex.Message, "Статусы документа");
                view.CloseWithResult(DialogResult.Cancel);
            }
            finally
            {
                busy = false;
                Utils.SetBusy(false, view);
            }
        }

        private async void OnOkClicked(object? sender, EventArgs e)
        {
            if (model == null || busy) return;
            if (model.Selected == null)
            {
                view.CloseWithResult(DialogResult.Cancel);
                return;
            }

            string reason = (view.Reason ?? string.Empty).Trim();
            string? error = model.Validate(reason);
            if (error != null)
            {
                view.ShowMessage(error, "Статусы документа");
                return;
            }

            if (!await CheckAsync(model.Selected.Value, model.SelectedDate)) return;

            if (model.SelectedIsFinal
                && !view.Confirm($"Статус «{model.SelectedName}» окончательный, изменить его потом нельзя. Продолжить?",
                                 "Статусы документа"))
                return;

            busy = true;
            view.OkEnabled = false;
            Utils.SetBusy(true, view);
            try
            {
                await source.SetAsync(model.CurrentId, model.Selected.Value, model.SelectedDate, reason);
                Utils.SetBusy(false, view);
                view.CloseWithResult(DialogResult.OK);
            }
            catch (Exception ex)
            {
                Utils.SetBusy(false, view);
                view.ShowMessage("Ошибка при смене статуса: " + ex.Message, "Статусы документа");
                busy = false;
                Show();
            }
            finally
            {
                busy = false;
                Utils.SetBusy(false, view);
            }
        }

        /// <summary>
        /// Замечания источника перед переходом (у складского документа — нехватка, чужая бронь, место).
        /// true — можно продолжать: замечаний нет или пользователь согласился с предупреждениями.
        /// </summary>
        private async Task<bool> CheckAsync(int toStatusId, DateTime date)
        {
            IReadOnlyList<StatusRemark> remarks;
            busy = true;
            view.OkEnabled = false;
            Utils.SetBusy(true, view);
            try
            {
                remarks = await source.CheckAsync(toStatusId, date);
            }
            catch (Exception ex)
            {
                if (view is Control { IsDisposed: true }) return false;
                Utils.SetBusy(false, view);
                view.ShowMessage("Ошибка при проверке документа: " + ex.Message, "Статусы документа");
                return false;
            }
            finally
            {
                busy = false;
                if (view is not Control { IsDisposed: true })
                {
                    Utils.SetBusy(false, view);
                    Show();
                }
            }

            // Пока шла проверка, пользователь мог закрыть форму или выбрать другое
            if (view is Control { IsDisposed: true }) return false;
            if (model?.Selected != toStatusId || model.SelectedDate != date) return false;

            if (remarks.Any(r => r.IsError))
            {
                view.ShowMessage("Изменить статус нельзя:\n" + Lines(remarks.Where(r => r.IsError)), "Статусы документа");
                return false;
            }
            return remarks.Count == 0
                || view.Confirm("Обратите внимание:\n" + Lines(remarks) + "\n\nПродолжить?", "Статусы документа");
        }

        private const int MaxRemarks = 15;

        private static string Lines(IEnumerable<StatusRemark> remarks)
        {
            List<string> lines = remarks.Select(r => "• " + r.Message).ToList();
            string text = string.Join("\n", lines.Take(MaxRemarks));
            return lines.Count > MaxRemarks ? text + $"\n… и ещё {lines.Count - MaxRemarks}" : text;
        }

        private void Show()
        {
            if (model == null) return;
            view.ShowStatuses(model.Rows());
            view.OkEnabled = !busy && model.Selected != null;
            view.ReasonEnabled = model.ReasonRequired;
            // Переходы, закрытые правами, важнее подсказки «назад не возвращается»: иначе она неверна
            view.Hint = model.Selected == null && source.RightsHint.Length > 0 ? source.RightsHint : model.Hint;
            if (!model.ReasonRequired) view.Reason = string.Empty;
        }
    }
}
