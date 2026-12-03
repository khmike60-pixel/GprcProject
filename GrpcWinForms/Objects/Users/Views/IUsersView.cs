using GrpcCommonNet.Library.Common;
using System.ComponentModel;

namespace GrpcWinForms.Objects.Users.Views
{
    public interface IUsersView : IUserDialogs
    {
        bool DialogMode { get; }
        User SelectedItem { get; set; }
        BindingList<User> Users { set; }

        User? CurrentSelectedUser { get; }

        /// <summary>Пользователи, строки которых отмечены в первой колонке грида.</summary>
        IList<User> CheckedUsers { get; }

        /// <summary>Добавляет пользователя в грид новой строкой перед текущей (без полной перезагрузки списка).</summary>
        void InsertUserBeforeCurrent(User user);

        /// <summary>Заменяет данные пользователя в гриде, обновляя только его строку.</summary>
        void ReplaceUser(User oldUser, User newUser);

        /// <summary>Убирает удалённых пользователей из грида (без полной перезагрузки); отметки оставшихся сохраняются.</summary>
        void RemoveUsers(IEnumerable<User> users);

        void CloseWithResult(System.Windows.Forms.DialogResult result);

        event EventHandler? ViewLoaded;
        event EventHandler? RefreshRequested;
        event EventHandler? ItemDoubleClicked;

        event EventHandler? CreateRequested;
        event EventHandler? EditRequested;
        event EventHandler? DeleteRequested;
    }
}
