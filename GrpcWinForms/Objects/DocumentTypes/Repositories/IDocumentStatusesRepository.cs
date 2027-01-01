using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.DocumentStatus;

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

        /// <summary>
        /// Изменение названия статуса. viewTypeId — представление: название задаётся в нём
        /// (пустое — как у типа); 0 — название у типа.
        /// </summary>
        /// <returns>Изменённый статус (как его вернул сервер)</returns>
        Task<DocumentStatus> UpdateAsync(DocumentStatus status, int viewTypeId = 0);

        /// <summary>
        /// Единственный метод удаления (один статус — список из одного элемента).
        /// Частичное удаление не выбрасывает исключение: возвращаются неудалённые с причиной.
        /// </summary>
        Task<List<UndeletedItem>> DeleteAsync(IEnumerable<int> ids);

        /// <summary>Переходы, разрешённые из формы типа или представления.</summary>
        Task<List<DocumentStatusTransition>> GetTransitionsAsync(int viewTypeId);

        /// <summary>
        /// Заменяет все переходы из статуса в форме типа или представления viewTypeId;
        /// пустой список — переходов нет. systemStatusIds — переходы, которые выполняет только система.
        /// </summary>
        /// <returns>Новые переходы из статуса (как их вернул сервер)</returns>
        Task<List<DocumentStatusTransition>> SetTransitionsAsync(int viewTypeId, int fromStatusId,
            IEnumerable<int> toStatusIds, IEnumerable<int> systemStatusIds);

        /// <summary>
        /// Переносит статусы и переходы типа в другие типы того же вида: во все или ни в один.
        /// withNames — и названия статусов.
        /// </summary>
        /// <returns>Что изменилось в каждом получателе</returns>
        Task<List<StatusTransferItem>> TransferAsync(int fromTypeId, IEnumerable<int> toTypeIds, bool withNames);
    }
}
