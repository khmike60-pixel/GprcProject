using GrpcWinForms.Objects.Statuses.Models;

namespace GrpcWinForms.Objects.Statuses.Views
{
    /// <summary>Форма статусов документа (SetStatusForm) для SetStatusPresenter.</summary>
    public interface ISetStatusView
    {
        /// <summary>Вид документа: «Заявка на бронь».</summary>
        string DocumentKind { set; }

        /// <summary>Номер и дата: «1234 от 15.06.2026».</summary>
        string DocumentNumberDate { set; }

        /// <summary>Показать статусы: по StatusControl на каждый (создаются при первом вызове).</summary>
        void ShowStatuses(IReadOnlyList<StatusRow> rows);

        /// <summary>Кнопка OK: есть несохранённые изменения.</summary>
        bool OkEnabled { set; }

        void ShowMessage(string text, string caption = "");
        void CloseWithResult(DialogResult result);

        event EventHandler? ViewLoaded;
        event EventHandler? OkClicked;
        event EventHandler? CancelClicked;

        /// <summary>Пользователь поставил или снял отметку статуса.</summary>
        event EventHandler<StatusCheckEventArgs>? StatusCheckChanged;

        /// <summary>Пользователь изменил дату статуса.</summary>
        event EventHandler<StatusDateEventArgs>? StatusDateChanged;
    }

    public sealed class StatusCheckEventArgs : EventArgs
    {
        public StatusCheckEventArgs(int statusId, bool isChecked) { StatusId = statusId; Checked = isChecked; }
        public int StatusId { get; }
        public bool Checked { get; }
    }

    public sealed class StatusDateEventArgs : EventArgs
    {
        public StatusDateEventArgs(int statusId, DateTime? date) { StatusId = statusId; Date = date; }
        public int StatusId { get; }
        public DateTime? Date { get; }
    }
}
