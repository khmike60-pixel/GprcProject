using GrpcCommonNet.Library.Common;
using GrpcWinForms.Objects.Users.Repositories;
using GrpcWinForms.Objects.Users.Views;
using System.ComponentModel;
using Application = GrpcCommonNet.Library.Common.Application;

namespace GrpcWinForms.Objects.Users.Presenters
{
    public class UsersAppPresenter
    {
        private readonly IUsersAppView view;
        private readonly IUsersRepository usersRepository;
        private readonly IApplicationUsersRepository appUsersRepository;
        private readonly UserCrud userCrud;

        // Номера последних запросов: ответ на устаревший запрос игнорируется
        private int usersRequestId;
        private int appsRequestId;

        // Приложения, назначенные текущему пользователю (по последнему обновлению)
        private List<ApplicationUser> currentApplicationUsers = new();

        public UsersAppPresenter(IUsersAppView view)
            : this(view, new UsersRepository(), new ApplicationUsersRepository())
        {
        }

        public UsersAppPresenter(
            IUsersAppView view,
            IUsersRepository usersRepository,
            IApplicationUsersRepository appUsersRepository)
        {
            this.view = view ?? throw new ArgumentNullException(nameof(view));
            this.usersRepository = usersRepository ?? throw new ArgumentNullException(nameof(usersRepository));
            this.appUsersRepository = appUsersRepository ?? throw new ArgumentNullException(nameof(appUsersRepository));
            userCrud = new UserCrud(this.view, this.usersRepository);

            this.view.ViewLoaded += (s, e) => SafeAsync.Run(this.view, () => RefreshUsersAsync());
            this.view.RefreshUsersRequested += (s, e) => SafeAsync.Run(this.view, () => RefreshUsersAsync());
            this.view.UsersSelectionChanged += (s, e) => SafeAsync.Run(this.view, RefreshAppsAsync);
            this.view.RefreshAppsRequested += (s, e) => SafeAsync.Run(this.view, RefreshAppsAsync);

            this.view.CreateUserRequested += (s, e) => SafeAsync.Run(this.view, CreateUserAsync);
            this.view.EditUserRequested += (s, e) => SafeAsync.Run(this.view, EditUserAsync);
            this.view.DeleteUserRequested += (s, e) => SafeAsync.Run(this.view, DeleteUsersAsync);

            this.view.AppNewRequested += (s, e) => SafeAsync.Run(this.view, AddApplicationsAsync);
            this.view.AppDeleteRequested += (s, e) => SafeAsync.Run(this.view, DeleteApplicationsAsync);
        }

        #region Обновление данных

        public async Task RefreshUsersAsync()
        {
            int requestId = ++usersRequestId;
            try
            {
                view.ShowUsersLoader();

                var filter = new UsersFilter
                {
                    Login = view.LoginFilter.Trim(),
                    ApplicationName = view.ApplicationFilter.Trim(),
                    IsBlocked = view.IsBlockedFilter
                };

                List<User> users = await usersRepository.GetUsersAsync(filter, UserFieldMasks.Full);
                if (requestId != usersRequestId) return;

                view.Users = new BindingList<User>(users);
            }
            catch (Exception ex)
            {
                if (requestId == usersRequestId)
                    view.ShowMessage("Ошибка при получении пользователей: " + ex.Message, "Ошибка");
            }
            finally
            {
                if (requestId == usersRequestId)
                    view.HideUsersLoader();
            }
        }

        public async Task RefreshAppsAsync()
        {
            int requestId = ++appsRequestId;

            User? user = view.CurrentSelectedUser;
            if (user == null)
            {
                currentApplicationUsers = new();
                view.Applications = new BindingList<ApplicationUser>();
                view.HideAppsLoader();
                return;
            }

            try
            {
                view.ShowAppsLoader();

                List<ApplicationUser> list = await appUsersRepository.GetApplicationUsersAsync(user.Id);
                if (requestId != appsRequestId) return;

                currentApplicationUsers = list;
                view.Applications = new BindingList<ApplicationUser>(list);
            }
            catch (Exception ex)
            {
                if (requestId == appsRequestId)
                    view.ShowMessage("Ошибка при получении приложений пользователя: " + ex.Message, "Ошибка");
            }
            finally
            {
                if (requestId == appsRequestId)
                    view.HideAppsLoader();
            }
        }

        #endregion

        #region Пользователи

        private async Task CreateUserAsync()
        {
            User? created = await userCrud.CreateAsync();
            if (created == null) return;

            view.InsertUserBeforeCurrent(created);

            // Текущая строка стала другой записью: обновляем только её приложения.
            await RefreshAppsAsync();
        }

        private async Task EditUserAsync()
        {
            User? user = view.CurrentSelectedUser;
            if (user == null)
            {
                view.ShowMessage("Выберите пользователя.", "Редактирование");
                return;
            }

            User? saved = await userCrud.EditAsync(user);
            if (saved != null)
                view.ReplaceUser(user, saved);
        }

        private async Task DeleteUsersAsync()
        {
            // Отмеченные строки, а если отметок нет — текущая строка
            List<User> users = view.CheckedUsers.ToList();
            if (users.Count == 0 && view.CurrentSelectedUser != null)
                users.Add(view.CurrentSelectedUser);

            IList<User> deleted = await userCrud.DeleteAsync(users);
            if (deleted.Count == 0) return;

            User? current = view.CurrentSelectedUser;
            bool currentDeleted = current != null && deleted.Any(d => ReferenceEquals(d, current));

            view.RemoveUsers(deleted);

            // Текущей стала другая запись: обновляем только её приложения.
            if (currentDeleted)
                await RefreshAppsAsync();
        }

        #endregion

        #region Приложения пользователя

        private async Task AddApplicationsAsync()
        {
            try
            {
                User? user = view.CurrentSelectedUser;
                if (user == null)
                {
                    view.ShowMessage("Выберите пользователя.", "Добавление приложений");
                    return;
                }

                IList<Application> chosen = view.ChooseApplications();
                if (chosen.Count == 0) return;

                HashSet<int> assignedIds = currentApplicationUsers
                    .Select(au => au.Application?.Id ?? 0)
                    .ToHashSet();

                List<int> newIds = chosen
                    .Select(a => a.Id)
                    .Where(id => !assignedIds.Contains(id))
                    .Distinct()
                    .ToList();

                if (newIds.Count == 0)
                {
                    view.ShowMessage("Выбранные приложения уже назначены пользователю.", "Добавление приложений");
                    return;
                }

                using IDisposable busy = GrpcWinForms.Models.Utils.Busy(view);
                await appUsersRepository.AddApplicationsAsync(user.Id, newIds);

                // Связи получают Id на сервере: читаем их, а в грид добавляем только новые строки
                int requestId = appsRequestId;
                List<ApplicationUser> list = await appUsersRepository.GetApplicationUsersAsync(user.Id);
                if (requestId != appsRequestId) return;         // уже выбран другой пользователь

                HashSet<int> shownIds = currentApplicationUsers.Select(au => au.Id).ToHashSet();
                List<ApplicationUser> added = list.Where(au => !shownIds.Contains(au.Id)).ToList();
                foreach (ApplicationUser link in Enumerable.Reverse(added))
                    view.InsertApplicationUserBeforeCurrent(link);
                currentApplicationUsers.AddRange(added);
            }
            catch (Exception ex)
            {
                view.ShowMessage("Ошибка при добавлении приложений: " + ex.Message, "Ошибка");
            }
        }

        private async Task DeleteApplicationsAsync()
        {
            try
            {
                User? user = view.CurrentSelectedUser;
                if (user == null)
                {
                    view.ShowMessage("Выберите пользователя.", "Удаление приложений");
                    return;
                }

                List<ApplicationUser> links = view.CheckedApplicationUsers.ToList();
                if (links.Count == 0)
                {
                    ApplicationUser? current = view.CurrentSelectedApplicationUser;
                    if (current == null)
                    {
                        view.ShowMessage("Выберите приложение.", "Удаление приложений");
                        return;
                    }
                    links.Add(current);
                }

                string question = links.Count == 1
                    ? $"Удалить приложение «{links[0].Application?.Name}» у пользователя «{user.UserLogin}»?"
                    : $"Удалить выбранные приложения ({links.Count}) у пользователя «{user.UserLogin}»?";
                if (!view.Confirm(question, "Удаление")) return;

                // Удаляем всегда одним методом: одну связь — списком из одного элемента.
                List<int> undeletedIds;
                using (GrpcWinForms.Models.Utils.Busy(view))
                    undeletedIds = await appUsersRepository.DeleteApplicationUsersAsync(links.Select(l => l.Id));
                var undeleted = new HashSet<int>(undeletedIds);

                List<ApplicationUser> deleted = links.Where(l => !undeleted.Contains(l.Id)).ToList();
                int notDeletedCount = links.Count - deleted.Count;

                if (deleted.Count > 0)
                {
                    view.RemoveApplicationUsers(deleted);
                    currentApplicationUsers.RemoveAll(au => deleted.Any(d => ReferenceEquals(d, au)));
                }

                if (notDeletedCount > 0)
                {
                    view.ShowMessage(
                        $"Не все данные были удалены: не удалено {notDeletedCount} из {links.Count}.",
                        "Удаление");
                }
            }
            catch (Exception ex)
            {
                view.ShowMessage("Ошибка при удалении приложений: " + ex.Message, "Ошибка");
            }
        }

        #endregion
    }
}
