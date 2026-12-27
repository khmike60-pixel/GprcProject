using GrpcCommonNet.Library.Common;

namespace GrpcWinForms.Objects.DocumentTypes.Views
{
    /// <summary>Форма редактирования одного статуса документа.</summary>
    public interface IDocumentStatusView
    {
        /// <summary>Редактируемый статус (форма работает с копией).</summary>
        DocumentStatus Status { get; set; }

        bool IsNew { get; }

        /// <summary>Меняется название статуса в представлении (пустое — как у основного типа).</summary>
        bool IsViewName { get; }

        /// <summary>Категории статуса (код базового статуса — наименование) для выбора у нового статуса.</summary>
        void SetCategories(IList<KeyValuePair<string, string>> categories);

        string NameText { get; set; }
        string ShortText { get; set; }
        int OrderValue { get; set; }
        /// <summary>Категория статуса (код базового статуса).</summary>
        string CodeText { get; set; }

        /// <summary>Категория и порядок задаются только у нового статуса; у существующего — только для чтения.</summary>
        bool KeyFieldsReadOnly { set; }

        void ShowMessage(string text, string caption = "");
        void CloseWithResult(System.Windows.Forms.DialogResult result);

        event EventHandler? ViewLoaded;
        event EventHandler? OkClicked;
        event EventHandler? CancelClicked;
    }
}
