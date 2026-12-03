using System.ComponentModel;

namespace GrpcWinForms.Controls
{
    /// <summary>
    /// Общее правило для гридов при CRUD-операциях: данные целиком не перезагружаются,
    /// а обновляется только затронутая строка (полное обновление — только по прямому вызову Refresh).
    /// Положение строки не зависит от текущей сортировки грида.
    /// </summary>
    public static class SmartGridCrud
    {
        /// <summary>
        /// Добавляет запись в список и показывает её в гриде новой строкой перед текущей строкой.
        /// Если грид пуст — строка добавляется в конец. Новая строка становится текущей.
        /// </summary>
        public static void InsertBeforeCurrent<T>(this SmartLib.SmartGrid grid, BindingList<T> list, T item)
            where T : class
        {
            ArgumentNullException.ThrowIfNull(grid);
            ArgumentNullException.ThrowIfNull(list);
            ArgumentNullException.ThrowIfNull(item);

            T? current = GetCurrentItem<T>(grid);
            List<T> markedItems = GetMarkedItems<T>(grid);

            grid.BeginUpdate();
            try
            {
                int index = current == null ? -1 : list.IndexOf(current);
                list.Insert(index < 0 ? list.Count : index, item);

                // Порядок строк в гриде может отличаться от порядка в списке (сортировка) —
                // проверяем фактическое положение и при необходимости переносим строку.
                int itemRow = FindRow(grid, item);
                int currentRow = current == null ? -1 : FindRow(grid, current);
                if (itemRow >= 0 && currentRow >= 0 && itemRow != currentRow - 1)
                {
                    int target = itemRow < currentRow ? currentRow - 1 : currentRow;
                    grid.Rows.Move(itemRow, target);
                }

                // Номера отмеченных строк после вставки сдвигаются — восстанавливаем отметки по записям.
                if (markedItems.Count > 0)
                {
                    List<int> rows = markedItems.Select(m => FindRow(grid, m)).Where(r => r >= 0).ToList();
                    grid.SelectedRows.Clear();
                    grid.SelectedRows.AddRange(rows);
                }
            }
            finally
            {
                grid.EndUpdate();
            }

            int newRow = FindRow(grid, item);
            if (newRow >= 0)
            {
                grid.Row = newRow;
                grid.ShowCell(newRow, Math.Max(grid.Col, grid.Cols.Fixed));
            }
        }

        /// <summary>
        /// Заменяет запись в списке и обновляет в гриде только её строку.
        /// Строка остаётся на своём месте и сохраняет статус текущей и отмеченной.
        /// </summary>
        public static void ReplaceItem<T>(this SmartLib.SmartGrid grid, BindingList<T> list, T oldItem, T newItem)
            where T : class
        {
            ArgumentNullException.ThrowIfNull(grid);
            ArgumentNullException.ThrowIfNull(list);
            ArgumentNullException.ThrowIfNull(oldItem);
            ArgumentNullException.ThrowIfNull(newItem);

            int index = list.IndexOf(oldItem);
            if (index < 0) return;

            int row = FindRow(grid, oldItem);
            bool wasCurrent = row >= 0 && row == grid.Row;
            List<int> markedRows = GetMarkedRows(grid);

            grid.BeginUpdate();
            try
            {
                list[index] = newItem;

                // Если грид при обновлении переставил строку согласно сортировке — возвращаем на место.
                int newRow = FindRow(grid, newItem);
                if (row >= 0 && newRow >= 0 && newRow != row)
                    grid.Rows.Move(newRow, row);

                if (markedRows.Count > 0)
                {
                    grid.SelectedRows.Clear();
                    grid.SelectedRows.AddRange(markedRows);
                }

                if (wasCurrent)
                    grid.Row = row;
            }
            finally
            {
                grid.EndUpdate();
            }
        }

        /// <summary>
        /// Удаляет записи из списка (и тем самым строки из грида) без полной перезагрузки данных.
        /// Отметки оставшихся записей сохраняются. Текущая запись остаётся текущей;
        /// если она удалена — текущей становится строка на том же месте (ближайшая после неё).
        /// </summary>
        public static void RemoveItems<T>(this SmartLib.SmartGrid grid, BindingList<T> list, IEnumerable<T> items)
            where T : class
        {
            ArgumentNullException.ThrowIfNull(grid);
            ArgumentNullException.ThrowIfNull(list);
            ArgumentNullException.ThrowIfNull(items);

            // Сравниваем по ссылке: у записей protobuf равенство значений, а нужны именно удалённые объекты.
            var toRemove = new HashSet<T>(items, ReferenceEqualityComparer.Instance);
            if (toRemove.Count == 0) return;

            T? current = GetCurrentItem<T>(grid);
            int currentRow = grid.Row;
            List<T> markedItems = GetMarkedItems<T>(grid);

            grid.BeginUpdate();
            try
            {
                for (int i = list.Count - 1; i >= 0; i--)
                {
                    if (toRemove.Contains(list[i]))
                        list.RemoveAt(i);
                }

                // Номера строк после удаления сдвинулись: отметки оставшихся записей восстанавливаем по объектам,
                // отметки удалённых отбрасываем.
                if (grid.SelectedRows != null)
                {
                    List<int> rows = markedItems
                        .Where(m => !toRemove.Contains(m))
                        .Select(m => FindRow(grid, m))
                        .Where(r => r >= 0)
                        .ToList();

                    grid.SelectedRows.Clear();
                    if (rows.Count > 0)
                        grid.SelectedRows.AddRange(rows);
                }

                int newCurrentRow = current != null && !toRemove.Contains(current)
                    ? FindRow(grid, current)
                    : -1;
                if (newCurrentRow < 0 && grid.Rows.Count > grid.Rows.Fixed)
                    newCurrentRow = Math.Clamp(currentRow, grid.Rows.Fixed, grid.Rows.Count - 1);

                if (newCurrentRow >= 0 && newCurrentRow != grid.Row)
                    grid.Row = newCurrentRow;
            }
            finally
            {
                grid.EndUpdate();
            }
        }

        private static T? GetCurrentItem<T>(SmartLib.SmartGrid grid) where T : class
        {
            int row = grid.Row;
            if (row < grid.Rows.Fixed || row >= grid.Rows.Count) return null;
            return grid.Rows[row].DataSource as T;
        }

        private static int FindRow(SmartLib.SmartGrid grid, object item)
        {
            for (int row = grid.Rows.Fixed; row < grid.Rows.Count; row++)
            {
                if (ReferenceEquals(grid.Rows[row].DataSource, item))
                    return row;
            }
            return -1;
        }

        private static List<int> GetMarkedRows(SmartLib.SmartGrid grid)
        {
            var result = new List<int>();
            if (grid.SelectedRows == null) return result;

            foreach (int row in grid.SelectedRows)
                result.Add(row);
            return result;
        }

        private static List<T> GetMarkedItems<T>(SmartLib.SmartGrid grid) where T : class
        {
            var result = new List<T>();
            foreach (int row in GetMarkedRows(grid))
            {
                if (row < grid.Rows.Fixed || row >= grid.Rows.Count) continue;
                if (grid.Rows[row].DataSource is T item)
                    result.Add(item);
            }
            return result;
        }
    }
}
