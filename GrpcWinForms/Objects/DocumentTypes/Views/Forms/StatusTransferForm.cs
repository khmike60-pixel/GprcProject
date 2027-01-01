using GrpcWinForms.Objects.DocumentTypes.Models;

namespace GrpcWinForms.Objects.DocumentTypes.Views.Forms
{
    /// <summary>
    /// «Перенос статусов»: типы, в которые переносятся статусы и переходы типа-источника. Типы отмечаются
    /// вручную. Серые отметить нельзя: сам источник, представления (ордера), проверенные и утверждённые типы.
    /// </summary>
    public partial class StatusTransferForm : Form
    {
        private readonly TreeDocumentType source;

        public StatusTransferForm(TreeDocumentType source, IReadOnlyList<TreeDocumentType> types)
        {
            InitializeComponent();
            this.source = source;
            lblSource.Text = $"Из типа: «{source.Name}»";
            FillTree(types);
            ShowCount();
        }

        /// <summary>Выбор пользователя (после «Перенести»).</summary>
        public StatusTransferChoice Choice =>
            new(AllNodes(tvTypes.Nodes).Where(n => n.Checked).Select(n => ((TreeDocumentType)n.Tag!).Id).ToList(), chkNames.Checked);

        private void FillTree(IReadOnlyList<TreeDocumentType> types)
        {
            var nodes = new Dictionary<int, TreeNode>();
            foreach (TreeDocumentType type in types)
            {
                string? reason = Reason(type);
                nodes[type.Id] = new TreeNode(reason == null ? type.Name : $"{type.Name} ({reason})")
                {
                    Tag = type,
                    ForeColor = reason == null ? SystemColors.WindowText : SystemColors.GrayText
                };
            }

            tvTypes.BeginUpdate();
            foreach (TreeDocumentType type in types)
            {
                TreeNodeCollection parent = nodes.TryGetValue(type.ParentId, out TreeNode? node) ? node.Nodes : tvTypes.Nodes;
                parent.Add(nodes[type.Id]);
            }
            tvTypes.ExpandAll();
            tvTypes.EndUpdate();
            if (tvTypes.Nodes.Count > 0) tvTypes.Nodes[0].EnsureVisible();
        }

        /// <summary>Почему в тип нельзя перенести статусы; null — можно.</summary>
        private string? Reason(TreeDocumentType type) =>
            type.Id == source.Id ? "источник"
            : type.BaseTypeId != 0 ? "представление"
            : type.IsApproved ? "утверждён"
            : type.IsChecked ? "проверен"
            : null;

        private static IEnumerable<TreeNode> AllNodes(TreeNodeCollection nodes) =>
            nodes.Cast<TreeNode>().SelectMany(n => AllNodes(n.Nodes).Prepend(n));

        private void ShowCount()
        {
            int count = Choice.TypeIds.Count;
            lblCount.Text = $"Отмечено типов: {count}";
            btnOk.Enabled = count > 0;
        }

        private void tvTypes_BeforeCheck(object? sender, TreeViewCancelEventArgs e)
        {
            if (e.Node?.Tag is TreeDocumentType type && Reason(type) != null) e.Cancel = true;
        }

        private void tvTypes_AfterCheck(object? sender, TreeViewEventArgs e) => ShowCount();

        private void btnOk_Click(object? sender, EventArgs e)
        {
            string names = chkNames.Checked ? "Названия статусов тоже заменятся." : "Названия статусов не изменятся.";
            if (MessageBox.Show(this,
                    $"Заменить статусы и переходы в отмеченных типах ({Choice.TypeIds.Count})?{Environment.NewLine}{names}",
                    Text, MessageBoxButtons.OKCancel, MessageBoxIcon.Question) != DialogResult.OK)
                return;
            DialogResult = DialogResult.OK;
        }
    }
}
