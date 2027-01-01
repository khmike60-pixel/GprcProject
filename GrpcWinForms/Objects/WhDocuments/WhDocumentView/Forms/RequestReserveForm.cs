using GrpcCommonNet.Library.Common;
using GrpcWinForms.Controls.TreeBox;
using GrpcWinForms.Objects.Contragents.Components;

namespace GrpcWinForms.Objects.WhDocuments.WhDocumentView.Forms
{
    /// <summary>
    /// Заявка на бронь (тип Request_Reserve, DocumentType_Form = RequestReserveForm).
    /// Задаётся срок брони в днях (IReserveDatesView); период показывается, когда товар забронирован. Даты операции на форме нет.
    /// </summary>
    public partial class RequestReserveForm : Form, IWhDocumentEditView, IReserveDatesView, ICommentView, IDocumentSumView, ICreateShipmentView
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
        public event EventHandler? CreateShipmentClicked;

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

        public RequestReserveForm()
        {
            InitializeComponent();
            sumContractControl1.ReadOnly = true;      // суммы только показываются
            presenter = new WhDocumentPresenter(this);

            Load += (s, e) => ViewLoaded?.Invoke(this, EventArgs.Empty);
            btnOk.Click += (s, e) => OkClicked?.Invoke(this, EventArgs.Empty);
            btnCancel.Click += (s, e) => CancelClicked?.Invoke(this, EventArgs.Empty);
            btnApply.Click += (s, e) => ApplyClicked?.Invoke(this, EventArgs.Empty);
            //btnStatuses.Click += (s, e) => StatusesClicked?.Invoke(this, EventArgs.Empty);
            btnStatusesToolStrip.Click += (s, e) => StatusesClicked?.Invoke(this, EventArgs.Empty);
            btnCreateShipment.Click += (s, e) => CreateShipmentClicked?.Invoke(this, EventArgs.Empty);
            btnRevertStatus.Click += (s, e) => RevertStatusClicked?.Invoke(this, EventArgs.Empty);

            // Любое изменение полей шапки — презентер сравнивает шапку с сохранённой и включает OK / Отмена / Применить
            HeaderFields.Watch(() => HeaderChanged?.Invoke(this, EventArgs.Empty),
                tbNo, tbDate, numReserveDays, cddSender, cddRecipient, tbStockSender, tbStockRecipient, tbComment);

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

        /// <summary>Дата операции: на форме брони её нет — хранится значение документа.</summary>
        public DateTime? OperationDate { get; set; }

        /// <summary>Комментарий (пожелания к брони).</summary>
        public string Comment
        {
            get => tbComment.Text;
            set => tbComment.Text = value ?? string.Empty;
        }

        public bool CommentReadOnly { set => tbComment.ReadOnly = value; }

        /// <summary>Сумма по документу (итог «Сумма с НДС» строк) — в блоке сумм.</summary>
        public decimal DocumentSum { set => sumContractControl1.textBoxSumContract.Value = value; }

        /// <summary>Срок брони, дней. Читается текст: Value во время ввода возвращало бы в поле прежнее число.</summary>
        public int ReserveDays
        {
            get => int.TryParse(numReserveDays.Text, out int days) ? days : 0;
            set => numReserveDays.Value = Math.Clamp(value, (int)numReserveDays.Minimum, (int)numReserveDays.Maximum);
        }

        public void ShowReservePeriod(DateTime? from, DateTime? to) =>
            lReservePeriod.Text = to == null ? string.Empty : $"по {to:dd.MM.yyyy}";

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
        public TreeBox TbPlaceTo { get => tbStockRecipient; set => tbStockRecipient = value; }

        public Controls.ProductsGrid LinesGrid => productsGrid1;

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

        public bool CreateShipmentEnabled { set => btnCreateShipment.Enabled = value; }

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
