using GrpcCommonNet.Library.Common;

namespace GrpcWinForms.Objects.DocumentTypes.Views
{
    /// <summary>Форма редактирования одного статуса документа.</summary>
    public interface IDocumentStatusView
    {
        /// <summary>Редактируемый статус (форма работает с копией).</summary>
        DocumentStatus Status { get; set; }

        bool IsNew { get; }

        string NameText { get; set; }
        string ShortText { get; set; }
        int OrderValue { get; set; }
        string CodeText { get; set; }

        /// <summary>Код и порядок задаются только у нового статуса; у существующего — только для чтения.</summary>
        bool KeyFieldsReadOnly { set; }

        void ShowMessage(string text, string caption = "");
        void CloseWithResult(System.Windows.Forms.DialogResult result);

        event EventHandler? ViewLoaded;
        event EventHandler? OkClicked;
        event EventHandler? CancelClicked;
    }
}
