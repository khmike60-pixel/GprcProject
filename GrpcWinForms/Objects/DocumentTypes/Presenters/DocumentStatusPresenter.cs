using GrpcCommonNet.Library.Common;
using GrpcWinForms.Objects.DocumentTypes.Views;

namespace GrpcWinForms.Objects.DocumentTypes.Presenters
{
    /// <summary>
    /// Форма одного статуса. У нового статуса задаются категория (одна из шести базовых) и порядок;
    /// у существующего — только наименования. В представлении (ордере) меняется только его название
    /// статуса; пустое название — как у основного типа.
    /// </summary>
    public class DocumentStatusPresenter
    {
        /// <summary>Категории статусов (documentstatus_base) по порядку.</summary>
        public static readonly IList<KeyValuePair<string, string>> Categories = new List<KeyValuePair<string, string>>
        {
            new("DRAFT", "Черновик"),
            new("CONFIRMED", "Подтверждён"),
            new("INPROCESS", "Исполняется"),
            new("EXECUTED", "Исполнен"),
            new("REJECTED", "Отклонён"),
            new("CANCELLED", "Отменён")
        };

        private readonly IDocumentStatusView view;

        public DocumentStatusPresenter(IDocumentStatusView view)
        {
            this.view = view ?? throw new ArgumentNullException(nameof(view));

            this.view.ViewLoaded += OnViewLoaded;
            this.view.OkClicked += OnOkClicked;
            this.view.CancelClicked += (s, e) => this.view.CloseWithResult(System.Windows.Forms.DialogResult.Cancel);
        }

        /// <summary>Заполняет поля формы из модели.</summary>
        private void OnViewLoaded(object? sender, EventArgs e)
        {
            DocumentStatus status = view.Status;

            view.SetCategories(Categories);
            view.NameText = status.Name ?? string.Empty;
            view.ShortText = status.Short ?? string.Empty;
            view.OrderValue = status.Order;
            view.CodeText = status.Code ?? string.Empty;

            // У существующего статуса меняются только наименования
            view.KeyFieldsReadOnly = !view.IsNew;
        }

        /// <summary>Проверяет введённые значения и переносит их в модель.</summary>
        private void OnOkClicked(object? sender, EventArgs e)
        {
            string name = view.NameText.Trim();
            if (name.Length == 0 && !view.IsViewName)
            {
                view.ShowMessage("Укажите наименование.", "Проверка данных");
                return;
            }

            string code = view.CodeText.Trim().ToUpperInvariant();
            if (view.IsNew && code.Length == 0)
            {
                view.ShowMessage("Укажите категорию статуса.", "Проверка данных");
                return;
            }

            DocumentStatus status = view.Status;
            status.Name = name;
            status.Short = view.ShortText.Trim();
            if (view.IsNew)
            {
                status.Order = view.OrderValue;
                status.Code = code;
            }

            view.Status = status;
            view.CloseWithResult(System.Windows.Forms.DialogResult.OK);
        }
    }
}
