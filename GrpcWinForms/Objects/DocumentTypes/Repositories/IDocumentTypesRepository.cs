using GrpcCommonNet.Library.Common;

namespace GrpcWinForms.Objects.DocumentTypes.Repositories
{
    /// <summary>
    /// Доступ к типам документов (gRPC-сервис).
    /// Все методы выбрасывают исключение, если сервер вернул ошибку.
    /// </summary>
    public interface IDocumentTypesRepository
    {
        /// <summary>Ветка типа с кодом headCode: предки, сам тип и потомки. Пустой код — весь справочник.</summary>
        Task<List<DocumentType>> GetBranchAsync(string? headCode, IEnumerable<string> fieldPaths);

        Task<DocumentType> GetAsync(int id);

        /// <returns>Созданный тип (как его вернул сервер)</returns>
        Task<DocumentType> CreateAsync(DocumentType documentType);

        /// <returns>Изменённый тип (как его вернул сервер)</returns>
        Task<DocumentType> UpdateAsync(DocumentType documentType);

        /// <param name="newParentId">0 — перенос в корень</param>
        Task<DocumentType> MoveAsync(int id, int newParentId);

        /// <summary>
        /// Единственный метод удаления (один тип — список из одного элемента).
        /// Частичное удаление не выбрасывает исключение: возвращаются неудалённые с причиной.
        /// </summary>
        Task<List<UndeletedItem>> DeleteAsync(IEnumerable<int> ids);
    }
}
