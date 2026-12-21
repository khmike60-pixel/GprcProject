using GrpcCommonNet.Library.Common;
using GrpcWinForms.Models;
using GrpcWinForms.Objects.Statuses.Models;
using GrpcWinForms.Objects.Statuses.Views;

namespace GrpcWinForms.Objects.Statuses.Presenters
{
    /// <summary>
    /// Логика универсальной формы статусов. Вид документа скрыт за IStatusSource.
    /// Одна операция — один переход: пользователь задаёт дату (и причину), нажимает кнопку перехода,
    /// после подтверждения переход записывается сразу. Форма остаётся открытой и показывает
    /// новый статус, историю и следующие переходы. Закрытие возвращает OK, если статус менялся.
    /// </summary>
    public sealed class SetStatusPresenter
    {
        private readonly ISetStatusView view;
        private readonly IStatusSource source;
        private DocumentStatusInfo? info;
        private bool busy;
        private bool changed;

        /// <summary>Статус менялся (форма возвращает OK).</summary>
        public bool Changed => changed;

        public SetStatusPresenter(ISetStatusView view, IStatusSource source)
        {
            this.view = view ?? throw new ArgumentNullException(nameof(view));
            this.source = source ?? throw new ArgumentNullException(nameof(source));

            this.view.ViewLoaded += OnViewLoaded;
            this.view.TransitionClicked += OnTransitionClicked;
            this.view.CloseClicked += (s, e) =>
                this.view.CloseWithResult(changed ? DialogResult.OK : DialogResult.Cancel);
        }

        // async void обработчики: исключение закрыло бы приложение, поэтому перехватываем и показываем
        private async void OnViewLoaded(object? sender, EventArgs e)
        {
            view.DocumentKind = source.DocumentKind + ":";
            view.DocumentNumberDate = source.DocumentNumberDate;

            busy = true;
            Utils.SetBusy(true, view);
            try
            {
                Show(await source.LoadAsync());
            }
            catch (Exception ex)
            {
                Utils.SetBusy(false, view);
                view.ShowMessage("Ошибка при загрузке статуса: " + ex.Message, "Статусы документа");
                view.CloseWithResult(DialogResult.Cancel);
            }
            finally
            {
                busy = false;
                Utils.SetBusy(false, view);
            }
        }

        private async void OnTransitionClicked(object? sender, string toCode)
        {
            if (info == null || busy) return;

            string toName = info.Transitions.FirstOrDefault(t => t.Code == toCode)?.Name ?? toCode;
            string reason = (view.Reason ?? string.Empty).Trim();
            DateTime date = view.StatusDate;

            if (toCode == "REJECTED" && reason.Length == 0)
            {
                view.ShowMessage("Укажите причину отклонения.", "Статусы документа");
                return;
            }
            if (date > DateTime.Now)
            {
                view.ShowMessage("Дата статуса не может быть позже текущего момента.", "Статусы документа");
                return;
            }
            if (!view.Confirm($"Перевести документ в статус «{toName}» с датой {date:dd.MM.yyyy HH:mm}?", "Статусы документа"))
                return;

            busy = true;
            Utils.SetBusy(true, view);
            try
            {
                Show(await source.SetAsync(info.Current?.Code ?? string.Empty, toCode, date, reason));
                changed = true;
                view.Reason = string.Empty;
            }
            catch (Exception ex)
            {
                Utils.SetBusy(false, view);
                view.ShowMessage("Ошибка при смене статуса: " + ex.Message, "Статусы документа");
            }
            finally
            {
                busy = false;
                Utils.SetBusy(false, view);
            }
        }

        private void Show(DocumentStatusInfo value)
        {
            info = value;
            view.ShowCurrent(value.Current?.Name ?? string.Empty, value.Current?.Short ?? string.Empty, ToLocal(value.StatusDate));
            view.ShowHistory(value.History.Select(h => new StatusHistoryRow(
                ToLocal(h.StatusDate),
                h.From?.Name ?? string.Empty,
                h.To?.Name ?? string.Empty,
                h.Reason ?? string.Empty,
                (h.Audit?.CreateBy ?? string.Empty) + (h.IsSystem ? " (система)" : string.Empty),
                ToLocal(h.Audit?.CreateAt))).ToList());
            view.ShowTransitions(value.Transitions.OrderBy(t => t.Order)
                .Select(t => new StatusTransitionItem(t.Code, t.Name)).ToList());
            view.StatusDate = DateTime.Now;
        }

        private static DateTime? ToLocal(Google.Protobuf.WellKnownTypes.Timestamp? value) => value?.ToDateTime().ToLocalTime();
    }
}
