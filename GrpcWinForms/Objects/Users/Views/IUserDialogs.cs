using GrpcCommonNet.Library.Common;

namespace GrpcWinForms.Objects.Users.Views
{
    /// <summary>
    /// Диалоги и сообщения, нужные для работы с пользователями.
    /// Реализуется формами, в которых можно создавать, изменять и удалять пользователей.
    /// </summary>
    public interface IUserDialogs
    {
        /// <summary>
        /// Показывает форму пользователя. Возвращает изменённую копию или null, если пользователь отказался.
        /// </summary>
        User? EditUser(User user, bool isNew);

        void ShowMessage(string text, string caption = "");

        /// <summary>Запрос подтверждения у пользователя (true — подтвердил).</summary>
        bool Confirm(string text, string caption = "");
    }
}
