using Google.Protobuf.WellKnownTypes;
using GrpcCommonNet.Library.Common;
using GrpcWinForms.Models;
using GrpcWinForms.Objects.Statuses.Models;
using GrpcWinForms.Objects.Statuses.Views;

namespace GrpcWinForms.Objects.Statuses.Presenters
{
    /// <summary>
    /// Логика универсальной формы статусов. Вид документа скрыт за IStatusSource,
    /// правила отметок и дат — в StatusEditModel. OK записывает все шаги одной транзакцией,
    /// Cancel закрывает форму без записи.
    /// </summary>
    public sealed class SetStatusPresenter
    {
        private readonly ISetStatusView view;
        private readonly IStatusSource source;
        private StatusEditModel? model;
        private bool saving;

        public SetStatusPresenter(ISetStatusView view, IStatusSource source)
        {
            this.view = view ?? throw new ArgumentNullException(nameof(view));
            this.source = source ?? throw new ArgumentNullException(nameof(source));

            this.view.ViewLoaded += OnViewLoaded;
            this.view.OkClicked += OnOkClicked;
            this.view.CancelClicked += (s, e) => this.view.CloseWithResult(DialogResult.Cancel);
            this.view.StatusCheckChanged += (s, e) => Apply(m => m.Toggle(e.StatusId, e.Checked));
            this.view.StatusDateChanged += (s, e) =>
                Apply(m => e.Date is DateTime d ? m.SetDate(e.StatusId, d) : "Укажите дату статуса");
        }

        // async void обработчики: исключение закрыло бы приложение, поэтому перехватываем и показываем
        private async void OnViewLoaded(object? sender, EventArgs e)
        {
            view.DocumentKind = source.DocumentKind + ":";
            view.DocumentNumberDate = source.DocumentNumberDate;
            view.OkEnabled = false;

            Utils.SetBusy(true, view);
            try
            {
                Show(await source.LoadAsync());
            }
            catch (Exception ex)
            {
                Utils.SetBusy(false, view);
                view.ShowMessage("Ошибка при загрузке статусов: " + ex.Message, "Ошибка");
                view.CloseWithResult(DialogResult.Cancel);
            }
            finally
            {
                Utils.SetBusy(false, view);
            }
        }

        private async void OnOkClicked(object? sender, EventArgs e)
        {
            if (model == null || saving) return;
            if (!model.HasChanges)
            {
                view.CloseWithResult(DialogResult.Cancel);
                return;
            }

            var steps = model.Steps.Select(s => new StatusStep
            {
                StatusId = s.StatusId,
                StatusDate = s.Date is DateTime d ? Timestamp.FromDateTime(DateTime.SpecifyKind(d, DateTimeKind.Local).ToUniversalTime()) : null
            }).ToList();

            saving = true;
            view.OkEnabled = false;
            Utils.SetBusy(true, view);
            try
            {
                await source.SaveAsync(model.SavedCurrentId, steps);
                Utils.SetBusy(false, view);
                view.CloseWithResult(DialogResult.OK);
            }
            catch (Exception ex)
            {
                Utils.SetBusy(false, view);
                view.ShowMessage("Ошибка при записи статусов: " + ex.Message, "Статусы документа");
                view.OkEnabled = model.HasChanges;
            }
            finally
            {
                saving = false;
                Utils.SetBusy(false, view);
            }
        }

        /// <summary>Действие пользователя: ошибка — сообщение; в любом случае форма показывает состояние модели.</summary>
        private void Apply(Func<StatusEditModel, string?> action)
        {
            if (model == null) return;
            string? error = action(model);
            if (error != null) view.ShowMessage(error, "Статусы документа");
            view.ShowStatuses(model.Rows());
            view.OkEnabled = !saving && model.HasChanges;
        }

        private void Show(DocumentStatusMarks marks)
        {
            var statuses = marks.Marks.Select(m => new StatusInfo(
                m.Status.Id,
                m.Status.ParentId,
                m.Status.Name,
                m.Status.Order,
                ToLocal(m.StatusDate),
                m.Audit?.CreateBy,
                ToLocal(m.Audit?.CreateAt),
                string.IsNullOrEmpty(m.Audit?.UpdateBy) ? null : m.Audit.UpdateBy,
                ToLocal(m.Audit?.UpdateAt),
                m.IsCurrent));
            var transitions = marks.Transitions.Select(t => (t.FromStatusId, t.ToStatusId));

            model = new StatusEditModel(statuses, transitions, MainClass.User?.UserSymbol ?? string.Empty);
            view.ShowStatuses(model.Rows());
            view.OkEnabled = false;
        }

        private static DateTime? ToLocal(Timestamp? value) => value?.ToDateTime().ToLocalTime();
    }
}
