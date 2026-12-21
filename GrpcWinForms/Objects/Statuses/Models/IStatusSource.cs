using GrpcCommonNet.Library.Common;

namespace GrpcWinForms.Objects.Statuses.Models
{
    /// <summary>
    /// Источник статуса документа для универсальной формы статусов (SetStatusForm).
    /// Форма не знает вид документа: складской документ, договор и т.д. подключаются
    /// своей реализацией (WhDocumentStatusSource, ...). Сообщения proto общие: DocumentStatusInfo.
    /// </summary>
    public interface IStatusSource
    {
        /// <summary>Вид документа для заголовка формы: «Заявка на бронь».</summary>
        string DocumentKind { get; }

        /// <summary>Номер и дата документа: «1234 от 15.06.2026».</summary>
        string DocumentNumberDate { get; }

        /// <summary>Текущий статус, история и переходы пользователя (в представлении источника).</summary>
        Task<DocumentStatusInfo> LoadAsync();

        /// <summary>
        /// Один переход: из expectedCode (статус, который видел пользователь) в toCode.
        /// Возвращает статус, перечитанный из БД. Реализация сама сообщает об изменении документов.
        /// </summary>
        Task<DocumentStatusInfo> SetAsync(string expectedCode, string toCode, DateTime date, string reason);
    }
}
