using GrpcCommonNet.Library.Common;
using GrpcWinForms.Controls.TreeBox;
using GrpcWinForms.Objects.Contragents.Components;

namespace GrpcWinForms.Objects.WhDocuments.WhDocumentView
{
    /// <summary>Общие поля формы складского документа для WhDocumentPresenter.</summary>
    public interface IWhDocumentEditView : IWhDocumentView
    {
        string NumberText { get; set; }

        /// <summary>Дата документа.</summary>
        DateTime? DocumentDate { get; set; }

        /// <summary>Дата операции: у ордера — дата проведения, у заявки — желаемая дата отгрузки.</summary>
        DateTime? OperationDate { get; set; }

        /// <summary>Отправитель (своя организация).</summary>
        Contragent? Sender { get; set; }

        /// <summary>Получатель.</summary>
        Contragent? Recipient { get; set; }

        CompanyDropDown CddSender  { get; set; }
        CompanyDropDown CddRecipient { get; set; }

        TreeBox TbPlaceFrom {  get; set; }
        TreeBox TbPlaceTo  { get; set; }

        
        void ShowMessage(string text, string caption = "");
        void CloseWithResult(System.Windows.Forms.DialogResult result);

        event EventHandler? ViewLoaded;
        event EventHandler? OkClicked;
        event EventHandler? CancelClicked;
    }
}
