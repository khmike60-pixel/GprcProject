using GrpcCommonNet.Library.Common;

namespace GrpcWinForms.Objects.DocumentTypes.Views
{
    /// <summary>
    /// Диалоги и сообщения для работы со статусами документов.
    /// </summary>
    public interface IDocumentStatusDialogs
    {
        /// <summary>
        /// Показывает форму статуса. Возвращает изменённую копию или null, если пользователь отказался.
        /// viewName — меняется только название в представлении (пустое — как у типа).
        /// </summary>
        DocumentStatus? EditStatus(DocumentStatus status, bool isNew, bool viewName = false);

        void ShowMessage(string text, string caption = "");

        /// <summary>Запрос подтверждения у пользователя (true — подтвердил).</summary>
        bool Confirm(string text, string caption = "");
    }
}
