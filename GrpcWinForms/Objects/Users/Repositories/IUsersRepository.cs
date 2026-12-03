using GrpcCommonNet.Library.Common;

namespace GrpcWinForms.Objects.Users.Repositories
{
    /// <summary>
    /// Доступ к данным пользователей (gRPC-сервис).
    /// Все методы выбрасывают исключение, если сервер вернул ошибку.
    /// </summary>
    public interface IUsersRepository
    {
        /// <param name="filter">Условия отбора; null — без условий</param>
        /// <param name="fieldPaths">Поля, которые нужно вернуть (FieldMask)</param>
        Task<List<User>> GetUsersAsync(UsersFilter? filter, IEnumerable<string> fieldPaths);

        /// <returns>Созданный пользователь (как его вернул сервер)</returns>
        Task<User> CreateUserAsync(User user);

        /// <remarks>Пустой пароль означает «пароль не менять».</remarks>
        Task UpdateUserAsync(User user);

        /// <summary>
        /// Единственный метод удаления пользователей (одного удаляем списком из одного элемента).
        /// Частичное удаление не выбрасывает исключение: возвращается список неудалённых.
        /// </summary>
        /// <returns>Идентификаторы пользователей, которых удалить не удалось (пустой список — удалены все).</returns>
        Task<List<int>> DeleteUsersAsync(IEnumerable<int> userIds);
    }
}
