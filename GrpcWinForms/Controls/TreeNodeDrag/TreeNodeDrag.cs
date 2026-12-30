using C1.Win.FlexGrid;
using SmartLib;

namespace GrpcWinForms.Controls.TreeNodeDrag
{
    /// <summary>
    /// Перенос узлов дерева SmartGrid мышью. Обработчики мыши самого SmartGrid (AllowNodeMove) в SmartLib
    /// 1.0.2.9 не подписаны на события и не работают, поэтому перетаскивание ведёт этот класс.
    /// Курсор: NoMoveVert — сюда перенести можно, No — нельзя; Esc отменяет перенос.
    /// Сам перенос делает SmartGrid.MoveNode с событиями BeforeNodeMove и AfterNodeMove.
    /// AllowNodeMove у грида должен быть выключен: иначе после исправления SmartLib перенос выполнится дважды.
    /// </summary>
    public sealed class TreeNodeDrag
    {
        private const int Threshold = 5;                 // пикселей до начала переноса, чтобы не мешать щелчкам

        private readonly SmartGrid grid;
        private readonly Func<Node, Node, bool>? canDrop;
        private Node? source;
        private Point start;
        private bool dragging;

        /// <param name="grid">Грид с деревом, построенным BuildTree.</param>
        /// <param name="canDrop">Дополнительная проверка (переносимый узел, новый родитель); null — без неё.</param>
        public TreeNodeDrag(SmartGrid grid, Func<Node, Node, bool>? canDrop = null)
        {
            this.grid = grid ?? throw new ArgumentNullException(nameof(grid));
            this.canDrop = canDrop;

            grid.MouseDown += OnMouseDown;
            grid.MouseMove += OnMouseMove;
            grid.MouseUp += OnMouseUp;
            grid.KeyDown += OnKeyDown;
        }

        private void OnMouseDown(object? sender, MouseEventArgs e)
        {
            Stop();
            if (e.Button != MouseButtons.Left) return;

            Node? node = NodeAt(e.X, e.Y);
            if (node?.Parent == null) return;            // не узел или корень «...»: переносить нечего
            source = node;
            start = e.Location;
        }

        private void OnMouseMove(object? sender, MouseEventArgs e)
        {
            if (source == null) return;
            if (e.Button != MouseButtons.Left)           // кнопку отпустили вне грида
            {
                Stop();
                return;
            }

            if (!dragging)
            {
                if (Math.Abs(e.X - start.X) <= Threshold && Math.Abs(e.Y - start.Y) <= Threshold) return;
                dragging = true;
            }
            SetCursor(CanDrop(NodeAt(e.X, e.Y)) ? Cursors.NoMoveVert : Cursors.No);
        }

        private void OnMouseUp(object? sender, MouseEventArgs e)
        {
            Node? node = source;
            Node? target = dragging && e.Button == MouseButtons.Left ? NodeAt(e.X, e.Y) : null;
            bool drop = CanDrop(target);
            bool wasDragging = dragging;
            Stop();
            if (!wasDragging || node == null) return;

            // После завершения обработки мыши гридом: BeforeNodeMove может показать окно с вопросом
            grid.BeginInvoke(new Action(() =>
            {
                bool moved = drop && grid.MoveNode(node, target!);
                if (!moved && node.Row != null) grid.Row = node.Row.Index;     // выделение ушло за мышью — вернуть
            }));
        }

        private void OnKeyDown(object? sender, KeyEventArgs e)
        {
            if (!dragging || e.KeyCode != Keys.Escape) return;

            Node? node = source;
            Stop();
            if (node?.Row != null) grid.Row = node.Row.Index;
            e.Handled = true;
        }

        private bool CanDrop(Node? target)
        {
            if (source == null || target == null) return false;

            int row = target.Row.Index;
            return row != source.Row.Index
                && row != source.Parent.Row.Index        // уже лежит в этом родителе
                && !grid.IsSubroot(source, target)       // в собственную ветку нельзя
                && (canDrop == null || canDrop(source, target));
        }

        /// <summary>Узел дерева в точке грида; null — заголовок, итоги, пустое место.</summary>
        private Node? NodeAt(int x, int y)
        {
            if (!grid.ClientRectangle.Contains(x, y)) return null;

            HitTestInfo hit = grid.HitTest(x, y);
            if (hit.Type != HitTestTypeEnum.Cell || hit.Row < grid.Rows.Fixed || hit.Row >= grid.Rows.Count) return null;

            Row row = grid.Rows[hit.Row];
            return row.IsNode ? row.Node : null;
        }

        private void SetCursor(Cursor cursor)
        {
            if (grid.Cursor != cursor) grid.Cursor = cursor;
            Cursor.Current = cursor;                     // пока кнопка нажата, форма курсора сама не обновляется
        }

        private void Stop()
        {
            if (dragging) SetCursor(Cursors.Default);
            dragging = false;
            source = null;
        }
    }
}
