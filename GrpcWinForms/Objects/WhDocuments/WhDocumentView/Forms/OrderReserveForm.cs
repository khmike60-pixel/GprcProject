using GrpcCommonNet.Library.Common;
using GrpcWinForms.Controls.TreeBox;
using GrpcWinForms.Objects.Contragents.Components;

namespace GrpcWinForms.Objects.WhDocuments.WhDocumentView.Forms
{
    /// <summary>
    /// Ордер на бронь (тип Order_Reserve, DocumentType_Form = OrderReserveForm) — представление заявки на бронь.
    /// Период брони показывается из заявки, только для чтения (задаёт менеджер в заявке).
    /// </summary>
    public partial class OrderReserveForm : Form, IWhDocumentEditView, IReserveDatesView, ICommentView, IDocumentSumView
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

        public OrderReserveForm()
        {
            InitializeComponent();
            sumContractControl1.ReadOnly = true;      // суммы только показываются
            // Период брони задаёт менеджер в заявке; в ордере — только просмотр
            dtReserveDateFrom.ReadOnly = true;
            dtReserveDateTo.ReadOnly = true;
            presenter = new WhDocumentPresenter(this);

            Load += (s, e) => ViewLoaded?.Invoke(this, EventArgs.Empty);
            btnOk.Click += (s, e) => OkClicked?.Invoke(this, EventArgs.Empty);
            btnCancel.Click += (s, e) => CancelClicked?.Invoke(this, EventArgs.Empty);
            btnApply.Click += (s, e) => ApplyClicked?.Invoke(this, EventArgs.Empty);
            btnStatusesToolStrip.Click += (s, e) => StatusesClicked?.Invoke(this, EventArgs.Empty);
            btnRevertStatus.Click += (s, e) => RevertStatusClicked?.Invoke(this, EventArgs.Empty);

            // Любое изменение полей шапки — презентер сравнивает шапку с сохранённой и включает OK / Отмена / Применить
            foreach (Control control in new Control[] { tbNo, tbDate, dtReserveDateFrom, dtReserveDateTo, cddSender, cddRecipient, tbStockSender, tbStockRecipient, tbComment })
                control.TextChanged += (s, e) => HeaderChanged?.Invoke(this, EventArgs.Empty);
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

        /// <summary>Дата операции: на форме брони её нет — хранится значение документа.</summary>
        public DateTime? OperationDate { get; set; }

        public DateTime? ReserveDateFrom
        {
            get => dtReserveDateFrom.Value is DateTime d ? d.Date : null;
            set => dtReserveDateFrom.Value = value.HasValue ? value.Value.Date : DBNull.Value;
        }

        public DateTime? ReserveDateTo
        {
            get => dtReserveDateTo.Value is DateTime d ? d.Date : null;
            set => dtReserveDateTo.Value = value.HasValue ? value.Value.Date : DBNull.Value;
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

        public CompanyDropDown CddSender { get => cddSender; set => cddSender = value; }
        public CompanyDropDown CddRecipient { get => cddRecipient; set => cddRecipient = value; }
        public TreeBox TbPlaceFrom { get => tbStockSender; set => tbStockSender = value; }
        public TreeBox TbPlaceTo { get => tbStockRecipient; set => tbStockRecipient = value; }

        public Controls.ProductsGrid LinesGrid => productsGrid1;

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
