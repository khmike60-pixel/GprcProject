using GrpcCommonNet.Library.Common;

namespace GrpcWinForms.Objects.DocumentTypes.Repositories
{
    /// <summary>
    /// Доступ к статусам документов (gRPC-сервис).
    /// Все методы выбрасывают исключение, если сервер вернул ошибку.
    /// </summary>
    public interface IDocumentStatusesRepository
    {
        /// <summary>Статусы типа документа в порядке сортировки.</summary>
        Task<List<DocumentStatus>> GetByTypeAsync(int documentTypeId);

        /// <returns>Созданный статус (как его вернул сервер)</returns>
        Task<DocumentStatus> CreateAsync(DocumentStatus status);

        /// <returns>Изменённый статус (как его вернул сервер)</returns>
        Task<DocumentStatus> UpdateAsync(DocumentStatus status);

        /// <summary>
        /// Единственный метод удаления (один статус — список из одного элемента).
        /// Частичное удаление не выбрасывает исключение: возвращаются неудалённые с причиной.
        /// </summary>
        Task<List<UndeletedItem>> DeleteAsync(IEnumerable<int> ids);

        /// <summary>Переходы между статусами типа документа.</summary>
        Task<List<DocumentStatusTransition>> GetTransitionsAsync(int documentTypeId);

        /// <summary>Заменяет все переходы из статуса; пустой список — статус финальный.</summary>
        /// <returns>Новые переходы из статуса (как их вернул сервер)</returns>
        Task<List<DocumentStatusTransition>> SetTransitionsAsync(int fromStatusId, IEnumerable<int> toStatusIds);
    }
}
