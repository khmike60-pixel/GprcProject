using GrpcCommonNet.Library.Common;

namespace GrpcWinForms.Objects.Users.Repositories
{
    /// <summary>
    /// Поиск контрагентов для выпадающего списка в карточке пользователя.
    /// </summary>
    public interface IContragentLookupRepository
    {
        /// <summary>Возвращает первые контрагенты, подходящие под строку поиска.</summary>
        Task<IReadOnlyList<Contragent>> SearchAsync(string text);
    }
}
