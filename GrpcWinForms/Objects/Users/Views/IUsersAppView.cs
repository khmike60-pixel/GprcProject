using GrpcCommonNet.Library.Common;
using System.ComponentModel;
using Application = GrpcCommonNet.Library.Common.Application;

namespace GrpcWinForms.Objects.Users.Views
{
    public interface IUsersAppView : IUserDialogs
    {
        // Данные
        BindingList<User> Users { set; }
        BindingList<ApplicationUser> Applications { set; }

        // Фильтры списка пользователей
        string LoginFilter { get; }
        string ApplicationFilter { get; }

        /// <summary>null — все, false — только активные, true — только блокированные.</summary>
        bool? IsBlockedFilter { get; }

        // Текущий выбор и отмеченные строки
        User? CurrentSelectedUser { get; }
        ApplicationUser? CurrentSelectedApplicationUser { get; }
        IList<User> CheckedUsers { get; }
        IList<ApplicationUser> CheckedApplicationUsers { get; }

        /// <summary>Добавляет пользователя в грид новой строкой перед текущей (без полной перезагрузки списка).</summary>
        void InsertUserBeforeCurrent(User user);

        /// <summary>Заменяет данные пользователя в гриде, обновляя только его строку.</summary>
        void ReplaceUser(User oldUser, User newUser);

        /// <summary>Убирает удалённых пользователей из грида (без полной перезагрузки); отметки оставшихся сохраняются.</summary>
        void RemoveUsers(IEnumerable<User> users);

        /// <summary>Добавляет связь «пользователь — приложение» новой строкой перед текущей.</summary>
        void InsertApplicationUserBeforeCurrent(ApplicationUser applicationUser);

        /// <summary>Убирает удалённые связи «пользователь — приложение» из грида (без полной перезагрузки); отметки оставшихся сохраняются.</summary>
        void RemoveApplicationUsers(IEnumerable<ApplicationUser> applicationUsers);

        // Диалоги (редактирование пользователя, сообщения и подтверждения — в IUserDialogs)
        /// <summary>Показывает список приложений для выбора. Пустой список — ничего не выбрано.</summary>
        IList<Application> ChooseApplications();

        // Индикаторы загрузки
        void ShowUsersLoader();
        void HideUsersLoader();
        void ShowAppsLoader();
        void HideAppsLoader();

        // События
        event EventHandler? ViewLoaded;
        event EventHandler? UsersSelectionChanged;
        event EventHandler? RefreshUsersRequested;
        event EventHandler? RefreshAppsRequested;

        event EventHandler? CreateUserRequested;
        event EventHandler? EditUserRequested;
        event EventHandler? DeleteUserRequested;

        event EventHandler? AppNewRequested;
        event EventHandler? AppDeleteRequested;
    }
}
