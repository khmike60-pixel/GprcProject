using GrpcCommonNet.Library.Common;

namespace GrpcWinForms.Objects.Statuses.Models
{
    /// <summary>
    /// Источник статусов документа для универсальной формы статусов (SetStatusForm).
    /// Форма не знает вид документа: складской документ, договор и т.д. подключаются
    /// своей реализацией (WhDocumentStatusSource, ...). Сообщения proto общие: DocumentStatusMarks, StatusStep.
    /// </summary>
    public interface IStatusSource
    {
        /// <summary>Вид документа для заголовка формы: «Заявка на бронь».</summary>
        string DocumentKind { get; }

        /// <summary>Номер и дата документа: «1234 от 15.06.2026».</summary>
        string DocumentNumberDate { get; }

        /// <summary>Отметки всех статусов типа документа и разрешённые переходы.</summary>
        Task<DocumentStatusMarks> LoadAsync();

        /// <summary>
        /// Запись шагов одной транзакцией. expectedStatusId — текущий статус на момент загрузки:
        /// если на сервере он уже другой, сервер отклоняет запрос. Возвращает отметки, перечитанные из БД.
        /// Реализация сама сообщает об изменении документа (событие своего вида документов).
        /// </summary>
        Task<DocumentStatusMarks> SaveAsync(int expectedStatusId, IReadOnlyList<StatusStep> steps);
    }
}
