using GrpcCommonNet.Library.Common;

namespace GrpcWinForms.Objects.DocumentTypes.Views
{
    /// <summary>
    /// Диалоги и сообщения для работы с типами документов.
    /// </summary>
    public interface IDocumentTypeDialogs
    {
        /// <summary>
        /// Показывает форму типа документа. Возвращает изменённую копию или null, если пользователь отказался.
        /// </summary>
        DocumentType? EditDocumentType(DocumentType documentType, bool isNew);

        void ShowMessage(string text, string caption = "");

        /// <summary>Запрос подтверждения у пользователя (true — подтвердил).</summary>
        bool Confirm(string text, string caption = "");
    }
}
