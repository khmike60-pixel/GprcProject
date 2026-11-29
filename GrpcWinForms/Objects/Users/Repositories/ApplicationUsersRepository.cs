using GrpcCommonNet.Library.ApplicationUser;
using GrpcCommonNet.Library.Common;
using GrpcWinForms.GrpcUtils;

namespace GrpcWinForms.Objects.Users.Repositories
{
    public class ApplicationUsersRepository : IApplicationUsersRepository
    {
        public async Task<List<ApplicationUser>> GetApplicationUsersAsync(int userId)
        {
            var request = new ApplicationUserFilterRequest
            {
                UserId = userId,
                FieldMask = new Google.Protobuf.WellKnownTypes.FieldMask
                {
                    Paths = { "id", "application.id", "application.name", "application.db", "application.product" }
                }
            };

            ListApplicationUserResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.ApplicationUser.GetListApplicationUserAsync(request).ResponseAsync);

            response.Result.EnsureOk(
                "Не удалось получить приложения пользователя.",
                "Ошибка при получении приложений пользователя");

            return response.ApplicationUsers.ToList();
        }

        public async Task<List<ApplicationUser>> AddApplicationsAsync(int userId, IEnumerable<int> applicationIds)
        {
            var request = new AddIdsApplicationUserRequest { UserId = userId };
            request.ApplicationIds.AddRange(applicationIds);

            AddIdsApplicationUserResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.ApplicationUser.AddIdsApplicationUserAsync(request).ResponseAsync);

            response.Result.EnsureOk(
                "Добавить приложения пользователю не удалось.",
                "Ошибка при добавлении приложений пользователю");

            return response.ApplicationUsers.ToList();
        }

        public async Task DeleteApplicationUserAsync(int applicationUserId)
        {
            var request = new DeleteApplicationUserRequest { Id = applicationUserId };

            DeleteApplicationUserResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.ApplicationUser.DeleteApplicationUserAsync(request).ResponseAsync);

            response.Result.EnsureOk(
                "Удалить приложение у пользователя не удалось.",
                "Ошибка при удалении приложения у пользователя");
        }

        public async Task<List<int>> DeleteApplicationUsersAsync(IEnumerable<int> applicationUserIds)
        {
            var request = new DeleteIdsApplicationUserRequest();
            request.Ids.AddRange(applicationUserIds);

            UndeleteIdsApplicationUserResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.ApplicationUser.DeleteIdsApplicationUserAsync(request).ResponseAsync);

            response.Result.EnsureOk(
                "Удалить приложения у пользователя не удалось.",
                "Ошибка при удалении приложений у пользователя");

            return response.UndeletedApplicationUserIds.ToList();
        }
    }
}
