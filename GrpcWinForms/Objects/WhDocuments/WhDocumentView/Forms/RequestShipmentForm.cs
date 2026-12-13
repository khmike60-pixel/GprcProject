using GrpcCommonNet.Library.Common;
using GrpcWinForms.Controls.TreeBox;
using GrpcWinForms.Objects.Contragents.Components;

namespace GrpcWinForms.Objects.WhDocuments.WhDocumentView.Forms
{
    /// <summary>
    /// Заявка на отгрузку (тип Request_Shipment, DocumentType_Form = RequestShipmentForm).
    /// Дата операции заявки — желаемая дата отгрузки.
    /// </summary>
    public partial class RequestShipmentForm : Form, IWhDocumentEditView
    {
        private readonly WhDocumentPresenter presenter;

        public WhDocument Document { get; set; } = new WhDocument();
        public bool IsNew { get; set; }

        public event EventHandler? ViewLoaded;
        public event EventHandler? OkClicked;
        public event EventHandler? CancelClicked;

        public CompanyDropDown CddSender 
        { 
            get => cddSender;
            set => cddSender = value; 
        }

        public CompanyDropDown CddRecipient
        {
            get => cddRecipient;
            set => cddRecipient = value;
        }

        public RequestShipmentForm()
        {
            InitializeComponent();
            presenter = new WhDocumentPresenter(this);

            Load += (s, e) => ViewLoaded?.Invoke(this, EventArgs.Empty);
            btnOk.Click += (s, e) => OkClicked?.Invoke(this, EventArgs.Empty);
            btnCancel.Click += (s, e) => CancelClicked?.Invoke(this, EventArgs.Empty);

        }

        #region IWhDocumentEditView

        public string NumberText
        {
            get => tbNo.Text;
            set => tbNo.Value = value;
        }

        public DateTime? DocumentDate
        {
            get => tbDate.Value is DateTime d ? d.Date : null;
            set => tbDate.Value = value.HasValue ? value.Value.Date : DBNull.Value;
        }

        /// <summary>Желаемая дата отгрузки.</summary>
        public DateTime? OperationDate
        {
            get => tbShipmentDate.Value is DateTime d ? d.Date : null;
            set => tbShipmentDate.Value = value.HasValue ? value.Value.Date : DBNull.Value;
        }

        public Contragent? Sender
        {
            get => cddSender.SelectedCompany;
            set { if (value != null) cddSender.SelectedCompany = value; }
        }

        public Contragent? Recipient
        {
            get => cddRecipient.SelectedCompany;
            set { if (value != null) cddRecipient.SelectedCompany = value; }
        }

        public TreeBox TbPlaceFrom { get => tbStockSender; set => tbStockSender = value; }
        public TreeBox TbPlaceTo { get; set; }

        public void ShowMessage(string text, string caption = "") => MessageBox.Show(this, text, caption);

        public void CloseWithResult(DialogResult result)
        {
            DialogResult = result;
            Close();
        }

        #endregion
    }
}
