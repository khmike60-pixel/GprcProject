using GrpcCommonNet.Library.Common;

namespace GrpcWinForms.Objects.Users.Repositories
{
    /// <summary>
    /// Доступ к связям «пользователь — приложение» (gRPC-сервис).
    /// Все методы выбрасывают исключение, если сервер вернул ошибку.
    /// </summary>
    public interface IApplicationUsersRepository
    {
        Task<List<ApplicationUser>> GetApplicationUsersAsync(int userId);

        /// <returns>Созданные связи.</returns>
        Task<List<ApplicationUser>> AddApplicationsAsync(int userId, IEnumerable<int> applicationIds);

        Task DeleteApplicationUserAsync(int applicationUserId);

        /// <returns>Идентификаторы связей, которые удалить не удалось.</returns>
        Task<List<int>> DeleteApplicationUsersAsync(IEnumerable<int> applicationUserIds);
    }
}
