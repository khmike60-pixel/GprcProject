using GrpcWinForms.Objects.Statuses.Models;

namespace GrpcWinForms.Objects.Statuses.Views
{
    /// <summary>Форма статусов документа (SetStatusForm) для SetStatusPresenter.</summary>
    public interface ISetStatusView
    {
        /// <summary>Вид документа: «Заявка на бронь:».</summary>
        string DocumentKind { set; }

        /// <summary>Номер и дата: «1234 от 15.06.2026».</summary>
        string DocumentNumberDate { set; }

        bool OkEnabled { set; }

        /// <summary>Подсказка под статусами (что произойдёт; почему нельзя вернуть назад).</summary>
        string Hint { set; }

        /// <summary>Строки статусов (по StatusControl на статус).</summary>
        void ShowStatuses(IReadOnlyList<StatusRow> rows);

        /// <summary>Причина (обязательна для «Отклонен»).</summary>
        string Reason { get; set; }
        bool ReasonEnabled { set; }

        bool Confirm(string text, string caption = "");
        void ShowMessage(string text, string caption = "");
        void CloseWithResult(DialogResult result);

        event EventHandler? ViewLoaded;
        event EventHandler? OkClicked;
        event EventHandler? CancelClicked;

        /// <summary>Пользователь отметил или снял статус.</summary>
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
