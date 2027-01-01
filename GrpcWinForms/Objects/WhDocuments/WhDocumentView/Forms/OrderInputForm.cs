using GrpcCommonNet.Library.Common;
using GrpcWinForms.Controls.TreeBox;
using GrpcWinForms.Objects.Contragents.Components;

namespace GrpcWinForms.Objects.WhDocuments.WhDocumentView.Forms
{
    /// <summary>
    /// Ордер приёма на склад (тип Order_Input, DocumentType_Form = OrderInputForm).
    /// Дата операции ордера — дата проведения.
    /// </summary>
    public partial class OrderInputForm : Form, IWhDocumentEditView, ICommentView, IDocumentSumView, IViaContragentView, IActualDateView
    {
        private readonly WhDocumentPresenter presenter;

        public WhDocument Document { get; set; } = new WhDocument();
        public bool IsNew { get; set; }

        public event EventHandler? ViewLoaded;
        public event EventHandler? OkClicked;
        public event EventHandler? CancelClicked;
        public event EventHandler? ApplyClicked;
        public event EventHandler? StatusesClicked;
        public event EventHandler? RevertStatusClicked;
        public event EventHandler? HeaderChanged;

        public OrderInputForm()
        {
            InitializeComponent();
            sumContractControl1.ReadOnly = true;      // суммы только показываются
            presenter = new WhDocumentPresenter(this);

            Load += (s, e) => ViewLoaded?.Invoke(this, EventArgs.Empty);
            btnOk.Click += (s, e) => OkClicked?.Invoke(this, EventArgs.Empty);
            btnCancel.Click += (s, e) => CancelClicked?.Invoke(this, EventArgs.Empty);
            btnApply.Click += (s, e) => ApplyClicked?.Invoke(this, EventArgs.Empty);
            btnStatusesToolStrip.Click += (s, e) => StatusesClicked?.Invoke(this, EventArgs.Empty);
            btnRevertStatus.Click += (s, e) => RevertStatusClicked?.Invoke(this, EventArgs.Empty);

            // Любое изменение полей шапки — презентер сравнивает шапку с сохранённой и включает OK / Отмена / Применить
            HeaderFields.Watch(() => HeaderChanged?.Invoke(this, EventArgs.Empty),
                tbNo, tbDate, tbDateOperation, cddSender, cddRecipient, tbStockSender, tbStockRecipient, tbComment, personViaContragent);
        }

        #region IWhDocumentEditView

        public string NumberText
        {
            get => tbNo.Text;
            set => tbNo.Value = value;
        }

        public DateTime? DocumentDate
        {
            get => HeaderFields.DateOf(tbDate)?.Date;
            set => tbDate.Value = value.HasValue ? value.Value.Date : DBNull.Value;
        }

        /// <summary>Фактическая дата исполнения (дата и время) — дата складских операций.</summary>
        public DateTime? OperationDate
        {
            get => HeaderFields.DateOf(tbDateOperation);
            set => tbDateOperation.Value = value.HasValue ? value.Value : DBNull.Value;
        }

        public bool ActualDateReadOnly { set => tbDateOperation.ReadOnly = value; }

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

        public CompanyDropDown CddSender { get => cddSender; set => cddSender = value; }
        public CompanyDropDown CddRecipient { get => cddRecipient; set => cddRecipient = value; }
        public TreeBox TbPlaceFrom { get => tbStockSender; set => tbStockSender = value; }
        public TreeBox TbPlaceTo { get => tbStockRecipient; set => tbStockRecipient = value; }

        public Controls.ProductsGrid LinesGrid => productsGrid1;

        /// <summary>Через кого (физлицо).</summary>
        public Contragent? ViaContragent
        {
            get => personViaContragent.SelectedPerson;
            set => personViaContragent.SelectedPerson = value;
        }

        public bool ViaContragentReadOnly { set => personViaContragent.ReadOnly = value; }

        /// <summary>Комментарий к документу.</summary>
        public string Comment
        {
            get => tbComment.Text;
            set => tbComment.Text = value ?? string.Empty;
        }

        public bool CommentReadOnly { set => tbComment.ReadOnly = value; }

        /// <summary>Сумма по документу (итог «Сумма с НДС» строк) — в блоке сумм.</summary>
        public decimal DocumentSum { set => sumContractControl1.textBoxSumContract.Value = value; }

        public bool SaveEnabled
        {
            set
            {
                btnOk.Enabled = value;
                btnCancel.Enabled = value;
                btnApply.Enabled = value;
            }
        }

        public bool ApplyVisible { set => btnApply.Visible = value; }

        public bool StatusesEnabled { set => btnStatusesToolStrip.Enabled = value; }

        public bool RevertStatusEnabled { set => btnRevertStatus.Enabled = value; }

        public void ShowStatus(string text, string toolTip)
        {
            btnStatusesToolStrip.Text = text;
            btnStatusesToolStrip.ToolTipText = toolTip;
        }

        public void ShowMessage(string text, string caption = "") => MessageBox.Show(this, text, caption);

        public void CloseWithResult(DialogResult result)
        {
            DialogResult = result;
            Close();
        }

        #endregion

        
    }
}
