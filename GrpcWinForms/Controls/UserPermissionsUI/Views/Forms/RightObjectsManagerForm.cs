using C1.Win.Command;
using C1.Win.FlexGrid;
using GrpcWinForms.Controls.PermissionManager;
using GrpcWinForms.Controls.UserPermissionsUI.Models;
using GrpcWinForms.Controls.UserPermissionsUI.Presenters;
using GrpcWinForms.Controls.UserPermissionsUI.Services.Implementaions;
using GrpcWinForms.Controls.UserPermissionsUI.Services.Interfaces;
using GrpcWinForms.Controls.UserPermissionsUI.Views.Interfaces;
using SmartLib;
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Data;
using System.Drawing;
using System.Linq;
using System.Text;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace GrpcWinForms.Controls.UserPermissionsUI.Views.Forms
{
    public partial class RightObjectsManagerForm : Form, IRightObjectsManagerView
    {
        public event Action OnLoad;
        public event Action<RightObjectTreeModel> OnRefresh;
        public event Action<int> OnAdd;
        public event Action<RightObjectTreeModel> OnEdit;
        public event Action<RightObjectTreeModel> OnDelete;
        public event Action<RightObjectTreeModel, RightObjectTreeModel> OnMove;

        private readonly string _rightCode;

        /// <summary>Чьи объекты прав: локальные или глобальные.</summary>
        public RightsScope Scope { get; }

        /// <param name="rightCode">Объект прав самой формы.</param>
        public RightObjectsManagerForm(string rightCode, RightsScope scope)
        {
            _rightCode = rightCode;
            Scope = scope;

            InitializeComponent();
            Text = $"Объекты прав ({scope.Title})";
            SetCanEdit(false);          // до чтения прав

            Setup();

            _ = new RightObjectsManagerPresenter(this, new RightObjectsService(scope));
        }

        private void SetCanEdit(bool canEdit)
        {
            AddObjectRight.Enabled = canEdit;
            DeleteObjectRight.Enabled = canEdit;
            RightObjectsGrid.AllowEditing = canEdit;
            RightObjectsGrid.AllowNodeMove = canEdit;
        }

        private void Setup()
        {
            this.Load += new System.EventHandler(this.RightObjectsManagerForm_Load);
            // События грида подписаны в дизайнере; перенос узлов мышью ведёт сам SmartGrid (AllowNodeMove)
        }

        public void Refresh(IEnumerable<RightObjectTreeModel> data, RightObjectTreeModel selectedModel)
        {
            RightObjectsGrid.BeginUpdate();
            RightObjectsGrid.BuildTree(data);
            RightObjectsGrid.EndUpdate();

            int row = selectedModel == null ? -1 : FindRow(selectedModel.Id);
            RightObjectsGrid.Row = row >= 0 ? row : RightObjectsGrid.Rows.Fixed;

            BuildLevels();
            ShowBranch();
        }

        public void AddNode(RightObjectTreeModel model)
        {
            int parentRow = FindRow(model.ParentId);
            if (parentRow < 0) return;

            Node parent = RightObjectsGrid.Rows[parentRow].Node;
            Node node = parent.AddNode(NodeTypeEnum.LastChild, "");
            SetNode(node, model);
            parent.Expanded = true;
            RightObjectsGrid.Row = node.Row.Index;
            BuildLevels();
        }

        public void UpdateNode(RightObjectTreeModel model)
        {
            int row = FindRow(model.Id);
            if (row >= 0) SetNode(RightObjectsGrid.Rows[row].Node, model);
        }

        public void ResetNode(int id)
        {
            int row = FindRow(id);
            if (row >= 0) SetNode(RightObjectsGrid.Rows[row].Node, RightObjectsGrid.GetModelRow<RightObjectTreeModel>(row)!);
        }

        public void RemoveNode(int id)
        {
            int row = FindRow(id);
            if (row < 0) return;

            // После удаления курсор встаёт на следующую строку. Если это строка итогов или скрытый узел
            // чужой ветки, заранее ставим его на предыдущий узел того же родителя или на родителя
            int footerStart = RightObjectsGrid.Rows.Count - RightObjectsGrid.Footers.Descriptions.Count;
            if (RightObjectsGrid.Row == row && (toolStripButtonPath.Checked || row + 1 >= footerStart))
            {
                Node node = RightObjectsGrid.Rows[row].Node;
                Node next = node.PrevNode is { Row.Visible: true } previous ? previous : node.Parent;
                RightObjectsGrid.Row = next.Row.Index;
            }

            // Не Node.RemoveNode(): для последнего узла он удаляет и строку итогов
            RightObjectsGrid.Rows.Remove(row);
            BuildLevels();
        }

        /// <summary>Модель и видимые значения узла.</summary>
        private void SetNode(Node node, RightObjectTreeModel model)
        {
            node.Key = model;
            int row = node.Row.Index;
            RightObjectsGrid[row, "Name"] = model.Name;
            RightObjectsGrid[row, "Code"] = model.Code;
            RightObjectsGrid[row, "CheckAndApproveEnable"] = model.CheckAndApproveEnable;
        }

        /// <summary>Строка объекта права; 0 — корень дерева; нет — -1.</summary>
        private int FindRow(int id)
        {
            for (int row = RightObjectsGrid.Rows.Fixed; row < RightObjectsGrid.Rows.Count; row++)
                if (RightObjectsGrid.GetModelRow<RightObjectTreeModel>(row)?.Id == id) return row;
            return -1;
        }

        /// <summary>Объект текущей строки; у корня Id = 0, вне дерева — null.</summary>
        private RightObjectTreeModel? CurrentModel =>
            RightObjectsGrid.GetModelRow<RightObjectTreeModel>(RightObjectsGrid.Row);

        private void AddObjectRight_Click(object sender, EventArgs e) =>
            OnAdd?.Invoke(CurrentModel?.Id ?? 0);

        private void DeleteObjectRight_Click(object sender, EventArgs e)
        {
            if (CurrentModel is not { Id: > 0 } model)
            {
                MessageBox.Show("Удаление корня невозможно");
                return;
            }

            OnDelete?.Invoke(model);
        }

        private void RefreshRightObjects_Click(object sender, EventArgs e) =>
            OnRefresh?.Invoke(CurrentModel);

        private void RightObjectsGrid_AfterEdit(object sender, RowColEventArgs e)
        {
            var model = RightObjectsGrid.GetModelRow<RightObjectTreeModel>(e.Row);
            if (model == null) return;

            // В дереве модель остаётся прежней, пока сервер не сохранит правку
            var edited = new RightObjectTreeModel()
            {
                Id = model.Id,
                ParentId = model.ParentId,
                Name = (RightObjectsGrid[e.Row, "Name"]?.ToString() ?? "").Trim(),
                Code = (RightObjectsGrid[e.Row, "Code"]?.ToString() ?? "").Trim(),
                CheckAndApproveEnable = RightObjectsGrid[e.Row, "CheckAndApproveEnable"] is true
            };
            if (edited.Name == model.Name && edited.Code == model.Code
                && edited.CheckAndApproveEnable == model.CheckAndApproveEnable) return;

            OnEdit?.Invoke(edited);
        }

        private void RightObjectsGrid_BeforeEdit(object sender, RowColEventArgs e)
        {
            if (RightObjectsGrid.GetModelRow<RightObjectTreeModel>(e.Row) is not { Id: > 0 })
                e.Cancel = true;
        }

        #region Уровни и ветка

        /// <summary>Меню «Уровень группировок» по глубине дерева.</summary>
        private void BuildLevels()
        {
            int depth = RightObjectsGrid.GetDepth();
            if (toolStripButtonLevels.DropDownItems.Count == depth) return;

            toolStripButtonLevels.DropDownItems.Clear();
            for (int i = 1; i <= depth; i++)
            {
                int level = i;                       // своя копия для обработчика
                var item = new ToolStripMenuItem($"Уровень {level}");
                item.Click += (s, e) => ExpandTo(level);
                toolStripButtonLevels.DropDownItems.Add(item);
            }
        }

        /// <summary>Разворачивает всё дерево до уровня; «Только текущая ветка» при этом снимается.</summary>
        private void ExpandTo(int level)
        {
            RightObjectsGrid.BeginUpdate();
            try
            {
                toolStripButtonPath.Checked = false;
                ShowBranch();
                RightObjectsGrid.ExpandByLevel(level);

                // Текущий узел мог оказаться внутри свёрнутого: курсор — на ближайший видимый родитель
                Node? node = RightObjectsGrid.Row >= RightObjectsGrid.Rows.Fixed
                    ? RightObjectsGrid.Rows[RightObjectsGrid.Row].Node : null;
                while (node?.Parent != null && node.Level > level) node = node.Parent;
                if (node != null) RightObjectsGrid.Row = node.Row.Index;
            }
            finally
            {
                RightObjectsGrid.EndUpdate();
            }
        }

        private void toolStripButtonLevels_ButtonClick(object? sender, EventArgs e) => ExpandTo(1);

        private void toolStripButtonPath_Click(object? sender, EventArgs e) => ShowBranch();

        /// <summary>
        /// При «Только текущая ветка» видны текущий узел, его предки и потомки, иначе — все узлы. У корня
        /// ветка — всё дерево. Строка итогов не скрывается.
        /// </summary>
        private void ShowBranch()
        {
            Node? current = null;
            int row = RightObjectsGrid.Row;
            if (toolStripButtonPath.Checked && row >= RightObjectsGrid.Rows.Fixed)
                current = RightObjectsGrid.Rows[row].Node;

            var visible = new HashSet<int>();
            if (current != null)
            {
                for (Node? node = current; node != null; node = node.Parent) visible.Add(node.Row.Index);
                AddChildRows(current, visible);
            }

            RightObjectsGrid.BeginUpdate();
            try
            {
                for (int i = RightObjectsGrid.Rows.Fixed; i < RightObjectsGrid.Rows.Count; i++)
                    if (RightObjectsGrid.Rows[i].IsNode)
                        RightObjectsGrid.Rows[i].Visible = current == null || visible.Contains(i);
            }
            finally
            {
                RightObjectsGrid.EndUpdate();
            }
        }

        private static void AddChildRows(Node node, HashSet<int> rows)
        {
            foreach (Node child in node.Nodes)
            {
                rows.Add(child.Row.Index);
                AddChildRows(child, rows);
            }
        }

        #endregion

        private void RightObjectsGrid_AfterNodeMove(Node currentNode, Node parentNode, ref bool allowMove)
        {
            BuildLevels();
            OnMove?.Invoke((RightObjectTreeModel)currentNode.Key, parentNode.Key as RightObjectTreeModel);
        }

        private void RightObjectsGrid_BeforeNodeMove(Node currentNode, Node parentNode, ref bool allowMove)
        {
            if (RightObjectsGrid.IsSubroot(currentNode, parentNode))
            {
                MessageBox.Show("Невозможно переместить родительский объект в объект потомка.", "Ошибка перемещения", MessageBoxButtons.OK, MessageBoxIcon.Error);
                allowMove = false;
            }
            else
            {
                var result = MessageBox.Show($"Объект \"{currentNode.Data}\" будет перенесен в \"{parentNode.Data}\".\r\nПродолжить?",
                    "Изменение иерархии", MessageBoxButtons.OKCancel, MessageBoxIcon.Question);
                if (result == DialogResult.Cancel)
                    allowMove = false;
            }
        }

        private async void RightObjectsManagerForm_Load(object? sender, EventArgs e)
        {
            SetCanEdit(await Rights.CanEditAsync(this, _rightCode));
            if (IsDisposed) return;
            OnLoad?.Invoke();
        }
    }
}
