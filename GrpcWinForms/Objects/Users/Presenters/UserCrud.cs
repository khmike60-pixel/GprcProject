using GrpcCommonNet.Library.Common;
using GrpcWinForms.Objects.Users.Repositories;
using GrpcWinForms.Objects.Users.Views;

namespace GrpcWinForms.Objects.Users.Presenters
{
    /// <summary>
    /// Создание, изменение и удаление пользователей: диалоги, обращение к серверу, сообщения об ошибках.
    /// Используется презентерами всех форм, где можно управлять пользователями.
    /// </summary>
    public class UserCrud
    {
        private readonly IUserDialogs dialogs;
        private readonly IUsersRepository repository;

        public UserCrud(IUserDialogs dialogs, IUsersRepository repository)
        {
            this.dialogs = dialogs ?? throw new ArgumentNullException(nameof(dialogs));
            this.repository = repository ?? throw new ArgumentNullException(nameof(repository));
        }

        /// <returns>Созданный пользователь (с Id) или null, если пользователь отказался или данные не получены.</returns>
        public Task<User?> CreateAsync() => SaveWithDialogAsync(new User(), isNew: true);

        /// <returns>Сохранённые данные пользователя или null, если пользователь отказался.</returns>
        public Task<User?> EditAsync(User user) => SaveWithDialogAsync(user, isNew: false);

        /// <summary>
        /// Показывает форму пользователя и сохраняет результат.
        /// Если сервер вернул ошибку, форма открывается снова с введёнными данными,
        /// чтобы их можно было исправить, а не вводить заново.
        /// </summary>
        private async Task<User?> SaveWithDialogAsync(User draft, bool isNew)
        {
            while (true)
            {
                User? edited = dialogs.EditUser(draft, isNew);
                if (edited == null) return null;

                try
                {
                    if (isNew)
                    {
                        User created = await repository.CreateUserAsync(edited);
                        if (created.Id == 0)
                        {
                            dialogs.ShowMessage(
                                "Пользователь создан, но сервер не вернул его данные. Обновите список.",
                                "Внимание");
                            return null;
                        }
                        return MergeEntered(created, edited);
                    }

                    await repository.UpdateUserAsync(edited);
                    edited.UserPassword = string.Empty;
                    return edited;
                }
                catch (Exception ex)
                {
                    dialogs.ShowMessage(ex.Message, "Ошибка");
                    draft = edited;
                }
            }
        }

        /// <summary>Дополняет ответ сервера введёнными данными, если сервер вернул запись не полностью.</summary>
        private static User MergeEntered(User saved, User entered)
        {
            if (string.IsNullOrEmpty(saved.UserLogin)) saved.UserLogin = entered.UserLogin;
            if (string.IsNullOrEmpty(saved.UserSymbol)) saved.UserSymbol = entered.UserSymbol;
            if (saved.Contragent == null || saved.Contragent.Id == 0) saved.Contragent = entered.Contragent;
            saved.UserIsBlocked = entered.UserIsBlocked;
            saved.UserPassword = string.Empty;
            return saved;
        }

        /// <returns>
        /// true — удаление выполнялось (список нужно обновить, даже если часть записей не удалена);
        /// false — пользователь ничего не выбрал или отказался.
        /// </returns>
        public async Task<bool> DeleteAsync(IList<User> users)
        {
            if (users.Count == 0)
            {
                dialogs.ShowMessage("Выберите пользователя.", "Удаление");
                return false;
            }

            string question = users.Count == 1
                ? $"Удалить пользователя «{users[0].UserLogin}»?"
                : $"Удалить выбранных пользователей ({users.Count})?";
            if (!dialogs.Confirm(question, "Удаление")) return false;

            try
            {
                if (users.Count == 1)
                {
                    await repository.DeleteUserAsync(users[0].Id);
                }
                else
                {
                    List<int> undeletedIds = await repository.DeleteUsersAsync(users.Select(u => u.Id));
                    if (undeletedIds.Count > 0)
                    {
                        string logins = string.Join(", ",
                            users.Where(u => undeletedIds.Contains(u.Id)).Select(u => u.UserLogin));
                        dialogs.ShowMessage(
                            $"Не удалось удалить пользователей: {undeletedIds.Count} из {users.Count}.\n{logins}",
                            "Внимание");
                    }
                }
            }
            catch (Exception ex)
            {
                dialogs.ShowMessage("Ошибка при удалении пользователя: " + ex.Message, "Ошибка");
            }

            return true;
        }
    }
}
