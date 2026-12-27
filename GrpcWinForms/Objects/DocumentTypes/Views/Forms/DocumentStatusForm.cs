using GrpcCommonNet.Library.Common;
using GrpcWinForms.Objects.DocumentTypes.Presenters;

namespace GrpcWinForms.Objects.DocumentTypes.Views.Forms
{
    /// <summary>Форма редактирования одного статуса документа.</summary>
    public partial class DocumentStatusForm : Form, IDocumentStatusView
    {
        private readonly DocumentStatusPresenter presenter;

        public DocumentStatus Status { get; set; } = new DocumentStatus();

        /// <summary>true — создаётся новый статус.</summary>
        public bool IsNew { get; set; }

        /// <summary>true — меняется название статуса в представлении (пустое — как у основного типа).</summary>
        public bool IsViewName { get; set; }

        public event EventHandler? ViewLoaded;
        public event EventHandler? OkClicked;
        public event EventHandler? CancelClicked;

        public DocumentStatusForm()
        {
            InitializeComponent();
            presenter = new DocumentStatusPresenter(this);
        }

        public string NameText { get => textBoxName.Text; set => textBoxName.Text = value; }
        public string ShortText { get => textBoxShort.Text; set => textBoxShort.Text = value; }
        /// <summary>Категория: код выбранного элемента списка.</summary>
        public string CodeText
        {
            get => comboBoxCode.SelectedItem is KeyValuePair<string, string> item ? item.Key : string.Empty;
            set
            {
                for (int i = 0; i < comboBoxCode.Items.Count; i++)
                    if (comboBoxCode.Items[i] is KeyValuePair<string, string> item && item.Key == value)
                    {
                        comboBoxCode.SelectedIndex = i;
                        return;
                    }
                comboBoxCode.SelectedIndex = -1;
            }
        }

        public void SetCategories(IList<KeyValuePair<string, string>> categories)
        {
            comboBoxCode.Format -= ComboBoxCode_Format;
            comboBoxCode.Format += ComboBoxCode_Format;
            comboBoxCode.Items.Clear();
            foreach (var category in categories)
                comboBoxCode.Items.Add(category);
        }

        // Элемент списка: «Подтверждён (CONFIRMED)»
        private static void ComboBoxCode_Format(object? sender, ListControlConvertEventArgs e)
        {
            if (e.ListItem is KeyValuePair<string, string> item)
                e.Value = $"{item.Value} ({item.Key})";
        }

        public int OrderValue
        {
            get => (int)numericUpDownOrder.Value;
            set => numericUpDownOrder.Value = Math.Clamp(value, (int)numericUpDownOrder.Minimum, (int)numericUpDownOrder.Maximum);
        }

        public bool KeyFieldsReadOnly
        {
            set
            {
                comboBoxCode.Enabled = !value;
                numericUpDownOrder.Enabled = !value;
            }
        }

        public void ShowMessage(string text, string caption = "") => MessageBox.Show(this, text, caption);

        public void CloseWithResult(DialogResult result)
        {
            DialogResult = result;
            Close();
        }

        // Эти методы обязаны существовать — Designer ссылается на них
        private void DocumentStatusForm_Load(object? sender, EventArgs e)
        {
            ViewLoaded?.Invoke(this, EventArgs.Empty);
        }

        private void buttonOk_Click(object? sender, EventArgs e)
        {
            OkClicked?.Invoke(this, EventArgs.Empty);
        }

        private void buttonCancel_Click(object? sender, EventArgs e)
        {
            CancelClicked?.Invoke(this, EventArgs.Empty);
        }
    }
}
