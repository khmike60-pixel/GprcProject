namespace GrpcWinForms.Objects.Statuses.Views
{
    /// <summary>Строка истории статусов для показа.</summary>
    public sealed record StatusHistoryRow(DateTime? Date, string From, string To, string Reason, string Who, DateTime? WrittenAt);

    /// <summary>Переход, доступный пользователю: код и наименование нового статуса.</summary>
    public sealed record StatusTransitionItem(string Code, string Name);

    /// <summary>Форма статусов документа (SetStatusForm) для SetStatusPresenter.</summary>
    public interface ISetStatusView
    {
        /// <summary>Вид документа: «Заявка на бронь».</summary>
        string DocumentKind { set; }

        /// <summary>Номер и дата: «1234 от 15.06.2026».</summary>
        string DocumentNumberDate { set; }

        /// <summary>Текущий статус: наименование, краткое, дата.</summary>
        void ShowCurrent(string name, string shortName, DateTime? date);

        /// <summary>История переходов по порядку.</summary>
        void ShowHistory(IReadOnlyList<StatusHistoryRow> rows);

        /// <summary>Кнопки переходов, доступных пользователю (пусто — переходов нет).</summary>
        void ShowTransitions(IReadOnlyList<StatusTransitionItem> transitions);

        /// <summary>Дата нового статуса (по умолчанию — сейчас).</summary>
        DateTime StatusDate { get; set; }

        /// <summary>Причина (обязательна для «Отклонить»).</summary>
        string Reason { get; set; }

        bool Confirm(string text, string caption = "");
        void ShowMessage(string text, string caption = "");
        void CloseWithResult(DialogResult result);

        event EventHandler? ViewLoaded;

        /// <summary>Пользователь выбрал переход (код нового статуса).</summary>
        event EventHandler<string>? TransitionClicked;

        event EventHandler? CloseClicked;
    }
}
