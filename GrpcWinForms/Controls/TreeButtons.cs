using C1.Win.FlexGrid;
using SmartLib;
using System;
using System.Collections.Generic;
using System.Windows.Forms;

namespace GrpcWinForms.Controls
{
    /// <summary>
    /// Кнопки дерева «Уровень группировок» и «Только текущая ветка» плюс необязательный отбор узлов.
    /// После построения дерева вызывается Refresh, после смены отбора — Apply.
    /// </summary>
    internal sealed class TreeButtons
    {
        private readonly SmartGrid grid;
        private readonly ToolStripSplitButton levels;
        private readonly ToolStripButton branch;

        /// <summary>Отбор узлов: видны подходящие узлы и их родители; null — все.</summary>
        public Func<Node, bool>? Filter { get; set; }

        public TreeButtons(SmartGrid grid, ToolStripSplitButton levels, ToolStripButton branch)
        {
            this.grid = grid;
            this.levels = levels;
            this.branch = branch;
            levels.ButtonClick += (s, e) => ExpandTo(1);
            branch.Click += (s, e) => Apply();
        }

        /// <summary>Меню уровней по глубине дерева и видимость узлов.</summary>
        public void Refresh()
        {
            int depth = grid.GetDepth();
            if (levels.DropDownItems.Count != depth)
            {
                levels.DropDownItems.Clear();
                for (int i = 1; i <= depth; i++)
                {
                    int level = i;                       // своя копия для обработчика
                    var item = new ToolStripMenuItem($"Уровень {level}");
                    item.Click += (s, e) => ExpandTo(level);
                    levels.DropDownItems.Add(item);
                }
            }
            Apply();
        }

        /// <summary>Видимость узлов. Корень виден всегда, строка итогов не меняется.</summary>
        public void Apply()
        {
            Node? current = branch.Checked ? NodeAt(grid.Row) : null;
            HashSet<int>? inBranch = null;
            if (current != null)
            {
                inBranch = new HashSet<int>();
                AddParents(current, inBranch);
                AddChildren(current, inBranch);
            }

            HashSet<int>? found = null;
            if (Filter != null)
            {
                found = new HashSet<int>();
                for (int row = grid.Rows.Fixed; row < grid.Rows.Count; row++)
                    if (NodeAt(row) is { } node && Filter(node)) AddParents(node, found);
            }

            grid.BeginUpdate();
            try
            {
                for (int row = grid.Rows.Fixed; row < grid.Rows.Count; row++)
                    if (NodeAt(row) is { } node)
                        grid.Rows[row].Visible = node.Parent == null
                            || ((inBranch == null || inBranch.Contains(row)) && (found == null || found.Contains(row)));

                // Текущий узел скрыт отбором: курсор — на ближайший видимый родитель
                Node? visible = NodeAt(grid.Row);
                while (visible?.Parent != null && !visible.Row.Visible) visible = visible.Parent;
                if (visible != null && visible.Row.Index != grid.Row) grid.Row = visible.Row.Index;
            }
            finally
            {
                grid.EndUpdate();
            }
        }

        /// <summary>Разворачивает дерево до уровня; «Только текущая ветка» при этом снимается.</summary>
        private void ExpandTo(int level)
        {
            grid.BeginUpdate();
            try
            {
                branch.Checked = false;
                Apply();
                grid.ExpandByLevel(level);

                Node? node = NodeAt(grid.Row);
                while (node?.Parent != null && node.Level > level) node = node.Parent;
                if (node != null) grid.Row = node.Row.Index;
            }
            finally
            {
                grid.EndUpdate();
            }
        }

        private Node? NodeAt(int row) =>
            row >= grid.Rows.Fixed && row < grid.Rows.Count && grid.Rows[row].IsNode ? grid.Rows[row].Node : null;

        private static void AddParents(Node start, HashSet<int> rows)
        {
            for (Node? node = start; node != null; node = node.Parent) rows.Add(node.Row.Index);
        }

        private static void AddChildren(Node node, HashSet<int> rows)
        {
            foreach (Node child in node.Nodes)
            {
                rows.Add(child.Row.Index);
                AddChildren(child, rows);
            }
        }
    }
}
