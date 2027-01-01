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

        /// <summary>Строки документа (товары, работы, услуги).</summary>
        Controls.ProductsGrid LinesGrid { get; }

        
        /// <summary>Заголовок формы.</summary>
        string Text { get; set; }

        /// <summary>Доступность OK / Отмена / Применить (только когда шапка изменена).</summary>
        bool SaveEnabled { set; }

        /// <summary>Кнопка «Применить» (у сохранённого документа).</summary>
        bool ApplyVisible { set; }

        /// <summary>Кнопка статуса (только у сохранённого документа).</summary>
        bool StatusesEnabled { set; }

        /// <summary>«Откатить статус»: у сохранённого документа и при праве на откат.</summary>
        bool RevertStatusEnabled { set; }

        /// <summary>Текст и подсказка кнопки статуса: «Статус: Подтверждено» (как в форме контракта).</summary>
        void ShowStatus(string text, string toolTip);

        void ShowMessage(string text, string caption = "");
        void CloseWithResult(System.Windows.Forms.DialogResult result);

        event EventHandler? ViewLoaded;
        event EventHandler? OkClicked;
        event EventHandler? CancelClicked;

        /// <summary>«Применить»: сохранить шапку без закрытия формы.</summary>
        event EventHandler? ApplyClicked;

        /// <summary>«Статусы»: форма статусов документа.</summary>
        event EventHandler? StatusesClicked;

        /// <summary>Кнопка «Откатить статус» (откат последнего перехода; право на кнопку — через механизм прав).</summary>
        event EventHandler? RevertStatusClicked;

        /// <summary>Изменено одно из полей шапки.</summary>
        event EventHandler? HeaderChanged;
    }
}
