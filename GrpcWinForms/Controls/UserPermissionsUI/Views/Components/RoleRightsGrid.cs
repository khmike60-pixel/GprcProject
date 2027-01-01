using C1.Win.FlexGrid;
using GrpcCommonNet.Library.Common;
using GrpcWinForms.Controls.UserPermissionsUI.Models;
using System;
using System.Collections.Generic;
using System.Collections.Specialized;
using System.ComponentModel;
using System.Linq;
using System.Windows.Forms;

namespace GrpcWinForms.Controls.UserPermissionsUI.Views.Components
{
    /// <summary>Дерево объектов прав со значениями одной роли.</summary>
    public partial class RoleRightsGrid : UserControl
    {
        private const int Allowed = (int)PermissionValue.Edit;     // «Разрешено» у действия

        private readonly TreeButtons _treeButtons;
        private readonly Dictionary<int, Node> _nodes = new();      // узел по Id объекта

        /// <summary>Копия права с новыми значениями; true — изменён уровень, а не отметки.</summary>
        public event Action<RoleRightTreeModel, bool>? RightEdited;
        public event Action? RefreshRequested;

        /// <summary>Только просмотр: итоговые права субъекта.</summary>
        [DefaultValue(false)]
        public bool ReadOnly
        {
            get => !_rightsGrid.AllowEditing;
            set => _rightsGrid.AllowEditing = !value;
        }

        public RoleRightsGrid()
        {
            InitializeComponent();
            _treeButtons = new TreeButtons(_rightsGrid, toolStripButtonLevels, toolStripButtonPath);
            if (LicenseManager.UsageMode == LicenseUsageMode.Designtime) return;

            _rightsGrid.Cols["Name"].AllowEditing = false;
            _rightsGrid.Cols["Value"].DataType = typeof(int);

            // Действие: разрешено или нет — вместо уровней
            CellStyle action = _rightsGrid.Styles.Add("RightAction");
            action.DataType = typeof(int);
            action.DataMap = new ListDictionary { { 0, "Нет" }, { Allowed, "Разрешено" } };

            // Проверка и утверждение не предусмотрены — ячейка пустая
            CellStyle empty = _rightsGrid.Styles.Add("RightEmpty");
            empty.DataType = typeof(string);
            empty.Display = DisplayEnum.None;
        }

        /// <summary>Наименования уровней для разделов.</summary>
        public void SetLevels(IEnumerable<RightValueValue> levels)
        {
            var map = new ListDictionary();
            foreach (RightValueValue level in levels) map[(int)level.Value] = level.Name;
            _rightsGrid.Cols["Value"].DataMap = map;
        }

        /// <summary>
        /// Права роли. Если объекты те же (выбрали другую роль), меняются только значения: дерево остаётся
        /// развёрнутым, как было.
        /// </summary>
        public void ShowRights(IReadOnlyList<RoleRightTreeModel> rights)
        {
            _rightsGrid.BeginUpdate();
            try
            {
                if (!SameTree(rights)) Build(rights);
                else foreach (RoleRightTreeModel right in rights) Fill(right);
            }
            finally
            {
                _rightsGrid.EndUpdate();
            }
            _treeButtons.Refresh();
        }

        /// <summary>
        /// Записывает права в их узлы, на месте. Отбор «Только доступные» не пересчитывается: изменённая
        /// строка не должна исчезать из-под курсора.
        /// </summary>
        public void UpdateRights(IEnumerable<RoleRightTreeModel> rights)
        {
            _rightsGrid.BeginUpdate();
            try
            {
                foreach (RoleRightTreeModel right in rights) Fill(right);
            }
            finally
            {
                _rightsGrid.EndUpdate();
            }
        }

        /// <summary>Возвращает в узел сохранённое значение.</summary>
        public void ResetRight(int id)
        {
            if (_nodes.TryGetValue(id, out Node? node) && node.Key is RoleRightTreeModel saved) Fill(saved);
        }

        /// <summary>Сколько разделов вложено в объект (действия не считаются).</summary>
        public int NestedSections(int id) => _nodes.TryGetValue(id, out Node? node) ? CountSections(node) : 0;

        private static int CountSections(Node node) =>
            node.Nodes.Where(n => n.Key is RoleRightTreeModel { IsAction: false }).Sum(n => 1 + CountSections(n));

        /// <summary>В дереве те же объекты на тех же местах и с теми же наименованиями.</summary>
        private bool SameTree(IReadOnlyList<RoleRightTreeModel> rights) =>
            rights.Count > 0 && rights.Count == _nodes.Count
            && rights.All(r => _nodes.TryGetValue(r.Id, out Node? node) && node.Key is RoleRightTreeModel shown
                && shown.ParentId == r.ParentId && shown.Name == r.Name && shown.IsAction == r.IsAction
                && shown.CheckAndApproveEnable == r.CheckAndApproveEnable);

        private void Build(IReadOnlyList<RoleRightTreeModel> rights)
        {
            int currentId = _rightsGrid.GetModelRow<RoleRightTreeModel>(_rightsGrid.Row)?.Id ?? 0;

            _nodes.Clear();
            _rightsGrid.BuildTree(rights);

            for (int row = _rightsGrid.Rows.Fixed; row < _rightsGrid.Rows.Count; row++)
            {
                if (_rightsGrid.GetModelRow<RoleRightTreeModel>(row) is not { } right) continue;

                if (right.Id == 0)          // корень «...»: значений нет
                {
                    _rightsGrid[row, "Value"] = null;
                    SetStyle(row, "Value", "RightEmpty");
                }
                else
                {
                    _nodes[right.Id] = _rightsGrid.Rows[row].Node;
                    if (right.IsAction) SetStyle(row, "Value", "RightAction");
                }

                if (!right.CheckAndApproveEnable)
                {
                    SetStyle(row, "CheckValue", "RightEmpty");
                    SetStyle(row, "ApproveValue", "RightEmpty");
                }
            }

            _rightsGrid.Row = _nodes.TryGetValue(currentId, out Node? node) ? node.Row.Index : _rightsGrid.Rows.Fixed;
        }

        private void SetStyle(int row, string column, string style) =>
            _rightsGrid.SetCellStyle(row, _rightsGrid.Cols[column].Index, _rightsGrid.Styles[style]);

        private void Fill(RoleRightTreeModel right)
        {
            if (!_nodes.TryGetValue(right.Id, out Node? node)) return;
            node.Key = right;
            int row = node.Row.Index;
            _rightsGrid[row, "Value"] = right.Value;
            _rightsGrid[row, "CheckValue"] = right.CheckValue;
            _rightsGrid[row, "ApproveValue"] = right.ApproveValue;
        }

        private void _rightsGrid_BeforeEdit(object? sender, RowColEventArgs e)
        {
            RoleRightTreeModel? right = _rightsGrid.GetModelRow<RoleRightTreeModel>(e.Row);
            bool flag = _rightsGrid.Cols[e.Col].Name is "CheckValue" or "ApproveValue";
            if (right is not { Id: > 0 } || (flag && !right.CheckAndApproveEnable)) e.Cancel = true;
        }

        private void _rightsGrid_AfterEdit(object? sender, RowColEventArgs e)
        {
            if (_rightsGrid.GetModelRow<RoleRightTreeModel>(e.Row) is not { Id: > 0 } saved) return;

            // В узле модель остаётся прежней, пока сервер не сохранит правку
            RoleRightTreeModel edited = saved.Copy();
            edited.Value = Convert.ToInt32(_rightsGrid[e.Row, "Value"] ?? 0);
            edited.CheckValue = _rightsGrid[e.Row, "CheckValue"] is true;
            edited.ApproveValue = _rightsGrid[e.Row, "ApproveValue"] is true;

            bool levelChanged = edited.Value != saved.Value;
            if (!levelChanged && edited.CheckValue == saved.CheckValue && edited.ApproveValue == saved.ApproveValue) return;

            // Недоступный объект не проверяют и не утверждают
            if (levelChanged && edited.Value == 0) edited.CheckValue = edited.ApproveValue = false;

            RightEdited?.Invoke(edited, levelChanged);
        }

        private void RefreshRightObjects_Click(object? sender, EventArgs e) => RefreshRequested?.Invoke();

        private void ShowAll_Click(object? sender, EventArgs e) => SetFilter(false);

        private void ShowAvailable_Click(object? sender, EventArgs e) => SetFilter(true);

        private void toolStripSplitButton1_ButtonClick(object? sender, EventArgs e) => SetFilter(_treeButtons.Filter == null);

        /// <summary>«Все» или «Только доступные»: объекты с правом и их родители.</summary>
        private void SetFilter(bool onlyAvailable)
        {
            _treeButtons.Filter = onlyAvailable ? node => node.Key is RoleRightTreeModel { Value: > 0 } : null;
            toolStripSplitButton1.Text = (onlyAvailable ? толькоДоступныеToolStripMenuItem : всеToolStripMenuItem).Text;
            _treeButtons.Apply();
        }
    }
}
