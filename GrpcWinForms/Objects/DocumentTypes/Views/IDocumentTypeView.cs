using GrpcCommonNet.Library.Common;

namespace GrpcWinForms.Objects.DocumentTypes.Views
{
    public interface IDocumentTypeView
    {
        /// <summary>Редактируемый тип (копия). После OK содержит введённые значения.</summary>
        DocumentType DocumentType { get; set; }

        /// <summary>false — только просмотр.</summary>
        bool EditMode { get; }

        string NameText { get; set; }
        string CodeText { get; set; }
        string FormText { get; set; }
        string ViewMasterText { get; set; }
        string ViewDetailText { get; set; }
        string ParentName { set; }

        /// <summary>Тип валюты: Value выбранного элемента списка.</summary>
        int CurrencyTypeValue { get; set; }

        /// <summary>Индекс выбранной валюты страны (0-based).</summary>
        int CountryCurrencyIndex { get; set; }

        bool IsDefault { get; set; }
        bool IsContract { get; set; }
        bool IsContractVisible { set; }

        /// <summary>Вид документа (WH, CONTRACT, INVOICE; пусто — нет).</summary>
        string DocKind { get; set; }

        /// <summary>Вид задаётся только у головного типа (в корне); у подчинённого — наследуется, только чтение.</summary>
        bool DocKindEnabled { set; }

        void SetReadOnly(bool readOnly);
        void CloseWithResult(System.Windows.Forms.DialogResult result);
        void ShowMessage(string text, string caption = "");

        event EventHandler? ViewLoaded;
        event EventHandler? OkClicked;
        event EventHandler? CancelClicked;
    }
}
