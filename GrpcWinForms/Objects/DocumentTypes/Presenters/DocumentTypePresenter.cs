using GrpcCommonNet.Library.Common;
using GrpcWinForms.Objects.DocumentTypes.Views;

namespace GrpcWinForms.Objects.DocumentTypes.Presenters
{
    public class DocumentTypePresenter
    {
        private readonly IDocumentTypeView view;

        public DocumentTypePresenter(IDocumentTypeView view)
        {
            this.view = view ?? throw new ArgumentNullException(nameof(view));

            this.view.ViewLoaded += OnViewLoaded;
            this.view.OkClicked += OnOkClicked;
            this.view.CancelClicked += (s, e) => this.view.CloseWithResult(System.Windows.Forms.DialogResult.Cancel);
        }

        /// <summary>Заполняет поля формы из модели.</summary>
        private void OnViewLoaded(object? sender, EventArgs e)
        {
            if (view.DocumentType == null)
                view.DocumentType = new DocumentType();
            DocumentType documentType = view.DocumentType;

            if (documentType.CountryCurrencyId == 0)
                documentType.CountryCurrencyId = 1;

            view.NameText = documentType.Name ?? string.Empty;
            view.CodeText = documentType.Code ?? string.Empty;
            view.FormText = documentType.Form ?? string.Empty;
            view.ViewMasterText = documentType.ViewMaster ?? string.Empty;
            view.ViewDetailText = documentType.ViewDetail ?? string.Empty;
            view.ParentName = documentType.Parent?.Name ?? string.Empty;

            view.CurrencyTypeValue = documentType.CurrencyType;
            view.CountryCurrencyIndex = Math.Max(0, documentType.CountryCurrencyId - 1);

            view.IsDefault = documentType.IsDefault;
            view.IsContract = documentType.IsContract;

            // Вид документа задаётся у головного типа; подчинённые наследуют его (только чтение)
            view.DocKind = documentType.DocKind ?? string.Empty;
            bool isRoot = (documentType.Parent?.Id ?? 0) == 0;

            // «это Контракт» — к документам типа можно привязывать заявки, счета-фактуры, акты;
            // имеет смысл для контрактов с формой
            view.IsContractVisible = ((documentType.DocKind ?? string.Empty) == "CONTRACT"
                                      || (documentType.Code ?? string.Empty).Contains("Contract"))
                                     && !string.IsNullOrEmpty(documentType.Form);

            view.SetReadOnly(!view.EditMode);
            view.DocKindEnabled = isRoot;
        }

        /// <summary>Проверяет введённые значения и переносит их в модель.</summary>
        private void OnOkClicked(object? sender, EventArgs e)
        {
            string name = view.NameText.Trim();
            if (name.Length == 0)
            {
                view.ShowMessage("Укажите наименование.", "Проверка данных");
                return;
            }

            string code = view.CodeText.Trim();
            if (code.Length == 0)
            {
                view.ShowMessage("Укажите код.", "Проверка данных");
                return;
            }

            DocumentType documentType = view.DocumentType;
            documentType.Name = name;
            documentType.Code = code;
            documentType.Form = view.FormText.Trim();
            documentType.ViewMaster = view.ViewMasterText.Trim();
            documentType.ViewDetail = view.ViewDetailText.Trim();
            documentType.CurrencyType = view.CurrencyTypeValue;
            documentType.CountryCurrencyId = Math.Max(1, view.CountryCurrencyIndex + 1);
            documentType.IsDefault = view.IsDefault;
            documentType.IsContract = view.IsContract;
            documentType.DocKind = view.DocKind;    // сервер учитывает только у типа в корне

            view.DocumentType = documentType;
            view.CloseWithResult(System.Windows.Forms.DialogResult.OK);
        }
    }
}
