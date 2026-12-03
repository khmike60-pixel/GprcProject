using GrpcCommonNet.Library.Common;
using GrpcWinForms.Objects.Users.Repositories;
using GrpcWinForms.Objects.Users.Views;
using System.ComponentModel;

namespace GrpcWinForms.Objects.Users.Presenters
{
    public class UsersPresenter
    {
        private readonly IUsersView view;
        private readonly IUsersRepository repository;
        private readonly UserCrud userCrud;

        public UsersPresenter(IUsersView view)
            : this(view, new UsersRepository())
        {
        }

        public UsersPresenter(IUsersView view, IUsersRepository repository)
        {
            this.view = view ?? throw new ArgumentNullException(nameof(view));
            this.repository = repository ?? throw new ArgumentNullException(nameof(repository));
            userCrud = new UserCrud(this.view, this.repository);

            this.view.ViewLoaded += (s, e) => SafeAsync.Run(this.view, RefreshUsersAsync);
            this.view.RefreshRequested += (s, e) => SafeAsync.Run(this.view, RefreshUsersAsync);
            this.view.ItemDoubleClicked += OnItemDoubleClicked;

            this.view.CreateRequested += (s, e) => SafeAsync.Run(this.view, CreateUserAsync);
            this.view.EditRequested += (s, e) => SafeAsync.Run(this.view, EditUserAsync);
            this.view.DeleteRequested += (s, e) => SafeAsync.Run(this.view, DeleteUsersAsync);
        }

        private void OnItemDoubleClicked(object? sender, EventArgs e)
        {
            if (!view.DialogMode) return;
            // view.SelectedItem уже установлен view-ом (формой) при двойном клике
            view.CloseWithResult(System.Windows.Forms.DialogResult.OK);
        }

        public async Task RefreshUsersAsync()
        {
            try
            {
                List<User> users = await repository.GetUsersAsync(null, UserFieldMasks.Full);
                view.Users = new BindingList<User>(users);
            }
            catch (Exception ex)
            {
                view.ShowMessage("Ошибка при получении данных: " + ex.Message, "Ошибка");
            }
        }

        private async Task CreateUserAsync()
        {
            User? created = await userCrud.CreateAsync();
            if (created != null)
                view.InsertUserBeforeCurrent(created);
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
            if (deleted.Count > 0)
                view.RemoveUsers(deleted);
        }
    }
}
