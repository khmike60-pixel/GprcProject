using GrpcCommonNet.Library.Common;

namespace GrpcWinForms.Objects.Users.Views
{
    public interface IUserView
    {
        User User { get; set; }

        /// <summary>true — создаётся новый пользователь (пароль обязателен).</summary>
        bool IsNew { get; }

        string UserSymbol { get; }
        string UserLogin { get; }
        string UserPassword { get; }
        string UserName { get; }
        bool UserIsBlocked { get; }

        /// <summary>Поиск контрагентов для выпадающего списка. Задаётся презентером.</summary>
        Func<string, Task<IReadOnlyList<Contragent>>>? ContragentSearch { get; set; }

        /// <summary>Выбранный контрагент (отображается в поле выбора).</summary>
        Contragent? SelectedContragent { get; set; }

        event EventHandler? OkClicked;
        event EventHandler? CancelClicked;
        event EventHandler? ContragentSelectRequested;

        void CloseWithResult(System.Windows.Forms.DialogResult result);
        void ShowMessage(string text, string caption = "");

        /// <summary>Показывает список контрагентов для выбора. null — ничего не выбрано.</summary>
        Contragent? ChooseContragent();
    }
}
