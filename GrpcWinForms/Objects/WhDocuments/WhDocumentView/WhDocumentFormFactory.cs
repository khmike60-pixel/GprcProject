using GrpcCommonNet.Library.Common;
using GrpcWinForms.Objects.WhDocuments.WhDocumentView.Forms;

namespace GrpcWinForms.Objects.WhDocuments.WhDocumentView
{
    /// <summary>
    /// Создаёт форму складского документа по полю «Форма» его типа (DocumentType.Form).
    /// Формы лежат в пространстве имён WhDocumentView.Forms и реализуют IWhDocumentView.
    /// </summary>
    public static class WhDocumentFormFactory
    {
        /// <summary>Пространство имён, в котором ищутся формы документов.</summary>
        public static readonly string FormsNamespace = typeof(OrderOutputForm).Namespace!;

        /// <summary>У типа задана форма (документ этого типа можно создать и открыть).</summary>
        public static bool HasForm(DocumentType? type) => !string.IsNullOrWhiteSpace(type?.Form);

        /// <summary>
        /// Создаёт форму для типа документа. Ошибка (форма не задана, не найдена или не реализует
        /// IWhDocumentView) — InvalidOperationException с понятным текстом.
        /// </summary>
        public static Form Create(DocumentType? type)
        {
            if (type == null || !HasForm(type))
                throw new InvalidOperationException($"Для типа документа «{type?.Name}» не задана форма.");

            string name = type.Form.Trim();
            System.Type? formType = typeof(WhDocumentFormFactory).Assembly.GetType($"{FormsNamespace}.{name}");

            if (formType == null || formType.IsAbstract
                || !typeof(Form).IsAssignableFrom(formType)
                || !typeof(IWhDocumentView).IsAssignableFrom(formType))
            {
                throw new InvalidOperationException(
                    $"Форма «{name}» для типа «{type.Name}» не найдена в {FormsNamespace} или не реализует IWhDocumentView.");
            }

            var form = (Form)Activator.CreateInstance(formType)!;
            form.Text = type.Name;
            return form;
        }
    }
}
