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

        /// <summary>
        /// Открывает документ в форме его типа (у ордера — представления) рядом с формой owner.
        /// Документ уже открыт — активирует его форму. Ошибка формы — InvalidOperationException.
        /// </summary>
        public static void Open(System.Windows.Forms.Form owner, WhDocument document, bool isNew)
        {
            if (!isNew && document.Id > 0)
            {
                foreach (System.Windows.Forms.Form f in System.Windows.Forms.Application.OpenForms)
                    if (f is IWhDocumentView v && !v.IsNew && v.Document?.Id == document.Id
                        && (v.Document.View?.Id ?? 0) == (document.View?.Id ?? 0))   // заявка и ордер — разные формы
                    {
                        f.Activate();
                        return;
                    }
            }

            Form form = Create(document.View ?? document.Type);
            var view = (IWhDocumentView)form;
            view.IsNew = isNew;
            view.Document = document.Clone();      // форма правит копию: отмена ничего не меняет
            if (isNew) form.Text += " (новый)";

            if (owner.MdiParent != null)
            {
                form.MdiParent = owner.MdiParent;
                form.Show();
            }
            else
            {
                form.Show(owner);
            }
        }
    }
}
