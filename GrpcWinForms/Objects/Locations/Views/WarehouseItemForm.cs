using System.Text.RegularExpressions;

namespace GrpcWinForms.Objects.Locations.Views
{
    /// <summary>
    /// Диалог склада или места хранения: наименование и краткое обозначение (КО, 1–2 символа:
    /// латинские буквы и цифры). Родитель только показывается.
    /// </summary>
    public partial class WarehouseItemForm : Form
    {
        public WarehouseItemForm()
        {
            InitializeComponent();
        }

        /// <summary>Куда входит запись: город склада или склад/место для места хранения.</summary>
        public string ParentText { get => txtParent.Text; set => txtParent.Text = value; }

        public string ItemName { get => txtName.Text.Trim(); set => txtName.Text = value; }

        /// <summary>КО в верхнем регистре.</summary>
        public string ItemCode { get => txtCode.Text.Trim().ToUpperInvariant(); set => txtCode.Text = value; }

        private void btnOk_Click(object? sender, EventArgs e)
        {
            if (ItemName.Length == 0)
            {
                MessageBox.Show(this, "Укажите наименование.", Text, MessageBoxButtons.OK, MessageBoxIcon.Warning);
                txtName.Focus();
                return;
            }
            if (!Regex.IsMatch(ItemCode, "^[A-Z0-9]{1,2}$"))
            {
                MessageBox.Show(this, "Краткое обозначение — 1 или 2 символа: латинские буквы и цифры.", Text,
                    MessageBoxButtons.OK, MessageBoxIcon.Warning);
                txtCode.Focus();
                return;
            }
            DialogResult = DialogResult.OK;
            Close();
        }
    }
}
