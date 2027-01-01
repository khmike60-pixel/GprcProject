using GrpcCommonNet.Library.Common;

namespace GrpcWinForms.Objects.Statuses.Models
{
    /// <summary>
    /// Источник статуса документа для универсальной формы статусов (SetStatusForm).
    /// Форма не знает вид документа: складской документ, договор и т.д. подключаются
    /// своей реализацией (WhDocumentStatusSource, DocumentStatusSource ...). Сообщения proto общие:
    /// DocumentStatusInfo. Статусы — по id (у типа может быть несколько статусов одной категории).
    /// </summary>
    public interface IStatusSource
    {
        /// <summary>Вид документа для заголовка формы: «Заявка на бронь».</summary>
        string DocumentKind { get; }

        /// <summary>Номер и дата документа: «1234 от 15.06.2026».</summary>
        string DocumentNumberDate { get; }

        /// <summary>Текущий статус, история и переходы пользователя (в представлении источника).</summary>
        Task<DocumentStatusInfo> LoadAsync();

        /// <summary>Переходы, которые скрыты правами пользователя (для подсказки); пусто — таких нет.</summary>
        string RightsHint => string.Empty;

        /// <summary>
        /// Замечания перед переходом в toStatusId. Ошибка — переход не выполнится, предупреждение —
        /// решает пользователь. По умолчанию проверки нет.
        /// </summary>
        Task<IReadOnlyList<StatusRemark>> CheckAsync(int toStatusId, DateTime date) =>
            Task.FromResult<IReadOnlyList<StatusRemark>>(Array.Empty<StatusRemark>());

        /// <summary>
        /// Один переход: из expectedStatusId (статус, который видел пользователь) в toStatusId.
        /// Возвращает статус, перечитанный из БД. Реализация сама сообщает об изменении документов.
        /// </summary>
        Task<DocumentStatusInfo> SetAsync(int expectedStatusId, int toStatusId, DateTime date, string reason);
    }

    /// <summary>Замечание перед сменой статуса.</summary>
    public sealed record StatusRemark(bool IsError, string Message);
}
