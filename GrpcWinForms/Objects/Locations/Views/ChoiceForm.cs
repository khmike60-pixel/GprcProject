namespace GrpcWinForms.Objects.Locations.Views
{
    /// <summary>
    /// Выбор одной записи из списка: основной склад или место при объединении,
    /// место, в которое перенести, и т.п.
    /// </summary>
    public partial class ChoiceForm : Form
    {
        private sealed record Item(int Id, string Text)
        {
            public override string ToString() => Text;
        }

        public ChoiceForm()
        {
            InitializeComponent();
            lbItems.DoubleClick += (s, e) => { if (lbItems.SelectedItem != null) Accept(); };
        }

        /// <summary>Пояснение над списком.</summary>
        public string Prompt { get => lPrompt.Text; set => lPrompt.Text = value; }

        /// <summary>Выбранный Id; 0 — не выбран.</summary>
        public int SelectedId => (lbItems.SelectedItem as Item)?.Id ?? 0;

        /// <summary>Заполняет список; selectedId — строка, выбранная сразу.</summary>
        public void SetItems(IEnumerable<(int Id, string Text)> items, int selectedId = 0)
        {
            lbItems.BeginUpdate();
            lbItems.Items.Clear();
            foreach (var (id, text) in items)
            {
                int index = lbItems.Items.Add(new Item(id, text));
                if (id == selectedId) lbItems.SelectedIndex = index;
            }
            if (lbItems.SelectedIndex < 0 && lbItems.Items.Count > 0) lbItems.SelectedIndex = 0;
            lbItems.EndUpdate();
        }

        private void btnOk_Click(object? sender, EventArgs e) => Accept();

        private void Accept()
        {
            if (SelectedId == 0)
            {
                MessageBox.Show(this, "Выберите строку в списке.", Text);
                return;
            }
            DialogResult = DialogResult.OK;
            Close();
        }
    }
}
