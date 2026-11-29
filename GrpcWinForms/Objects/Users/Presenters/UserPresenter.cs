using GrpcCommonNet.Library.Common;
using GrpcWinForms.Objects.Users.Repositories;
using GrpcWinForms.Objects.Users.Views;

namespace GrpcWinForms.Objects.Users.Presenters
{
    public class UserPresenter
    {
        private readonly IUserView view;

        public UserPresenter(IUserView view)
            : this(view, new ContragentLookupRepository())
        {
        }

        public UserPresenter(IUserView view, IContragentLookupRepository contragents)
        {
            this.view = view ?? throw new ArgumentNullException(nameof(view));
            ArgumentNullException.ThrowIfNull(contragents);

            this.view.OkClicked += OnOkClicked;
            this.view.CancelClicked += (s, e) => this.view.CloseWithResult(System.Windows.Forms.DialogResult.Cancel);
            this.view.ContragentSelectRequested += OnContragentSelectRequested;
            this.view.ContragentSearch = contragents.SearchAsync;
        }

        private void OnContragentSelectRequested(object? sender, EventArgs e)
        {
            Contragent? contragent = view.ChooseContragent();
            if (contragent != null)
                view.SelectedContragent = contragent;
        }

        private void OnOkClicked(object? sender, EventArgs e)
        {
            string login = view.UserLogin.Trim();
            if (login.Length == 0)
            {
                view.ShowMessage("Укажите логин.", "Проверка данных");
                return;
            }

            // При создании пароль обязателен; при редактировании пустой пароль означает «не менять».
            if (view.IsNew && string.IsNullOrEmpty(view.UserPassword))
            {
                view.ShowMessage("Укажите пароль.", "Проверка данных");
                return;
            }

            // Переносим значения из view в модель
            User user = view.User;
            user.UserLogin = login;
            user.UserSymbol = view.UserSymbol.Trim();
            user.UserPassword = view.UserPassword;
            user.UserIsBlocked = view.UserIsBlocked;
            if (view.SelectedContragent != null)
                user.Contragent = view.SelectedContragent;

            view.User = user;
            view.CloseWithResult(System.Windows.Forms.DialogResult.OK);
        }
    }
}
