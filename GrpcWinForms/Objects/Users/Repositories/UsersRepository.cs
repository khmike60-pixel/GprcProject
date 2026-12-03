using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.User;
using GrpcWinForms.GrpcUtils;

namespace GrpcWinForms.Objects.Users.Repositories
{
    public class UsersRepository : IUsersRepository
    {
        public async Task<List<User>> GetUsersAsync(UsersFilter? filter, IEnumerable<string> fieldPaths)
        {
            var request = new UserFilterRequest
            {
                FieldMask = new Google.Protobuf.WellKnownTypes.FieldMask()
            };
            request.FieldMask.Paths.AddRange(fieldPaths);

            if (filter != null)
            {
                request.UserLogin = filter.Login;
                request.ApplicationName = filter.ApplicationName;
                request.ContragentId = filter.ContragentId;
                if (filter.IsBlocked.HasValue)
                    request.UserIsBlocked = filter.IsBlocked.Value;
            }

            ListUserResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.User.GetListUserAsync(request).ResponseAsync);

            response.Result.EnsureOk(
                "Не удалось получить список пользователей.",
                "Ошибка при получении пользователей");

            return response.Users.ToList();
        }

        public async Task<User> CreateUserAsync(User user)
        {
            var request = new CreateUserRequest
            {
                ContragentId = user.Contragent?.Id ?? 0,
                UserLogin = user.UserLogin ?? string.Empty,
                UserPassword = user.UserPassword ?? string.Empty,
                UserSymbol = user.UserSymbol ?? string.Empty,
                UserIsBlocked = user.UserIsBlocked
            };

            UserResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.User.CreateUserAsync(request).ResponseAsync);

            response.Result.EnsureOk(
                "Добавить пользователя не удалось.",
                "Ошибка при создании пользователя");

            return response.User ?? new User();
        }

        public async Task UpdateUserAsync(User user)
        {
            var request = new UpdateUserRequest
            {
                Id = user.Id,
                UserName = user.Contragent.Name,
                ContragentId = user.Contragent.Id,
                UserLogin = user.UserLogin ?? string.Empty,
                UserSymbol = user.UserSymbol ?? string.Empty,
                UserIsBlocked = user.UserIsBlocked
            };

            // Контрагента и пароль отправляем только если они заданы:
            // иначе сервер оставит прежние значения.
            if (user.Contragent != null && user.Contragent.Id != 0)
                request.ContragentId = user.Contragent.Id;

            if (!string.IsNullOrEmpty(user.UserPassword))
                request.UserPassword = user.UserPassword;

            UserResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.User.UpdateUserAsync(request).ResponseAsync);

            response.Result.EnsureOk(
                "Изменить данные пользователя не удалось.",
                "Ошибка при обновлении пользователя");
        }

        /// <summary>
        /// Единственный метод удаления пользователей: одного удаляем тем же вызовом, списком из одного элемента.
        /// Если часть записей удалить не удалось, исключение не выбрасывается, а возвращается список неудалённых.
        /// </summary>
        /// <returns>Идентификаторы пользователей, которых удалить не удалось (пустой список — удалены все).</returns>
        public async Task<List<int>> DeleteUsersAsync(IEnumerable<int> userIds)
        {
            var request = new DeleteIdsUserRequest();
            request.Ids.AddRange(userIds);

            UndeleteIdsUserResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.User.DeleteIdsUserAsync(request).ResponseAsync);

            List<int> undeletedIds = response.UndeletedIds.ToList();

            // Частичное удаление — не ошибка вызова: возвращаем список неудалённых,
            // а исключение бросаем только если сервер вернул ошибку без списка неудалённых.
            if (undeletedIds.Count == 0)
            {
                response.Result.EnsureOk(
                    "Удалить пользователей не удалось.",
                    "Ошибка при удалении пользователей");
            }

            return undeletedIds;
        }
    }
}
