using GrpcCommonNet.Library.Common;
using GrpcWinForms.Objects.DocumentTypes.Presenters;
using GrpcWinForms.Objects.DocumentTypes.Views;

namespace GrpcWinForms.Objects.DocumentTypes.Views.Forms
{
    public partial class DocumentTypeForm : Form, IDocumentTypeView
    {
        private readonly DocumentTypePresenter presenter;

        public DocumentType DocumentType { get; set; } = new DocumentType();

        /// <summary>false — только просмотр.</summary>
        public bool EditMode { get; set; } = false;

        /// <summary>Показывать признак «это Контракт» (ветка контрактов). Скрытый признак не меняется. Задаётся до показа.</summary>
        public bool ShowIsContract { get; set; } = true;

        public event EventHandler? ViewLoaded;
        public event EventHandler? OkClicked;
        public event EventHandler? CancelClicked;

        public DocumentTypeForm()
        {
            InitializeComponent();
            presenter = new DocumentTypePresenter(this);
        }

        #region IDocumentTypeView

        public string NameText
        {
            get => tbName.Text;
            set => tbName.Text = value;
        }

        public string CodeText
        {
            get => tbCode.Text;
            set => tbCode.Text = value;
        }

        public string FormText
        {
            get => tbForm.Text;
            set => tbForm.Text = value;
        }

        public string ViewMasterText
        {
            get => tbViewMaster.Text;
            set => tbViewMaster.Text = value;
        }

        public string ViewDetailText
        {
            get => tbViewDetail.Text;
            set => tbViewDetail.Text = value;
        }

        public string ParentName
        {
            set => tbParent.Text = value;
        }

        public int CurrencyTypeValue
        {
            get
            {
                try
                {
                    if (cbCurrency.SelectedItem != null)
                        return Convert.ToInt32(cbCurrency.SelectedItem.Value);
                }
                catch { }
                return 0;
            }
            set
            {
                // Ищем элемент списка по Value
                for (int i = 0; i < cbCurrency.Items.Count; i++)
                {
                    var item = cbCurrency.Items[i];
                    try
                    {
                        if (Convert.ToInt32(item.Value) == value)
                        {
                            cbCurrency.SelectedItem = item;
                            return;
                        }
                    }
                    catch { }
                }
            }
        }

        public int CountryCurrencyIndex
        {
            get => cbCountryCurrency.SelectedIndex;
            set
            {
                if (value >= 0 && value < cbCountryCurrency.Items.Count)
                    cbCountryCurrency.SelectedIndex = value;
            }
        }

        public bool IsDefault
        {
            get => chkDefault.Checked;
            set => chkDefault.Checked = value;
        }

        public bool IsContract
        {
            get => chkIsContract.Checked;
            set => chkIsContract.Checked = value;
        }

        public bool IsContractVisible
        {
            set => chkIsContract.Visible = value && ShowIsContract;
        }

        /// <summary>Виды документов (document_kinds): код — наименование.</summary>
        private static readonly KeyValuePair<string, string>[] DocKinds =
        {
            new("", "—"),
            new("WH", "Складские документы"),
            new("CONTRACT", "Контракты"),
            new("INVOICE", "Счета-фактуры")
        };

        private bool docKindEnabled = true;

        public string DocKind
        {
            get => cbDocKind.SelectedItem is KeyValuePair<string, string> item ? item.Key : string.Empty;
            set
            {
                EnsureDocKinds();
                int index = Array.FindIndex(DocKinds, k => k.Key == (value ?? string.Empty));
                if (index < 0)
                {
                    // неизвестный вид (добавлен в БД позже) — показываем код
                    cbDocKind.Items.Add(new KeyValuePair<string, string>(value!, value!));
                    index = cbDocKind.Items.Count - 1;
                }
                cbDocKind.SelectedIndex = index;
            }
        }

        public bool DocKindEnabled
        {
            set
            {
                docKindEnabled = value;
                cbDocKind.Enabled = value && EditMode;
            }
        }

        private void EnsureDocKinds()
        {
            if (cbDocKind.Items.Count > 0) return;
            cbDocKind.DisplayMember = "Value";
            foreach (var kind in DocKinds)
                cbDocKind.Items.Add(kind);
        }

        public void SetReadOnly(bool readOnly)
        {
            tbName.ReadOnly = tbCode.ReadOnly = tbForm.ReadOnly = tbViewDetail.ReadOnly = tbViewMaster.ReadOnly = readOnly;
            cbCurrency.ReadOnly = cbCountryCurrency.ReadOnly = readOnly;
            chkDefault.Enabled = chkIsContract.Enabled = !readOnly;
            cbDocKind.Enabled = !readOnly && docKindEnabled;
            btnOk.Enabled = !readOnly;
        }

        public void CloseWithResult(DialogResult result)
        {
            DialogResult = result;
            Close();
        }

        public void ShowMessage(string text, string caption = "") => MessageBox.Show(text, caption);

        #endregion

        #region Обработчики событий формы

        private void DocumentTypeForm_Load(object sender, EventArgs e)
        {
            // Список типов валют — элементы управления, заполняются формой
            cbCurrency.Items.Add(new C1.Win.Input.ComboBoxItem { DisplayText = "Базовая", Value = 0 });
            cbCurrency.Items.Add(new C1.Win.Input.ComboBoxItem { DisplayText = "Иная", Value = 1 });
            cbCurrency.Items.Add(new C1.Win.Input.ComboBoxItem { DisplayText = "УЕ/ЦБ", Value = 2 });
            cbCurrency.Items.Add(new C1.Win.Input.ComboBoxItem { DisplayText = "Другое", Value = 3 });
            cbCurrency.AutoCompleteMode = AutoCompleteMode.Suggest;
            cbCurrency.AutoCompleteSource = AutoCompleteSource.ListItems;
            cbCurrency.AutoSuggestMode = C1.Win.Input.AutoSuggestMode.StartsWith;

            ViewLoaded?.Invoke(this, EventArgs.Empty);
        }

        private void cbCurrency_SelectedItemChanged(object sender, EventArgs e)
        {
            // Значение читается презентером при OK (CurrencyTypeValue)
        }

        private void btnOk_Click(object sender, EventArgs e)
        {
            OkClicked?.Invoke(this, EventArgs.Empty);
        }

        private void btnCancel_Click(object sender, EventArgs e)
        {
            CancelClicked?.Invoke(this, EventArgs.Empty);
        }

        #endregion
    }
}
