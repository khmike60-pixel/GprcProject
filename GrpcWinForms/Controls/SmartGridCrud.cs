using System.ComponentModel;

namespace GrpcWinForms.Controls
{
    /// <summary>
    /// Общее правило для гридов при CRUD-операциях: данные целиком не перезагружаются,
    /// а обновляется только затронутая строка (полное обновление — только по прямому вызову Refresh).
    /// Грид привязан через GridBinding.BindList: пометки сохраняются по записям. Если включена
    /// сортировка, новая и изменённая строки встают на место по сортировке и остаются текущими.
    /// </summary>
    public static class SmartGridCrud
    {
        /// <summary>
        /// Добавляет запись в список перед текущей; если грид пуст — в конец. Новая строка становится текущей.
        /// </summary>
        public static void InsertBeforeCurrent<T>(this SmartLib.SmartGrid grid, BindingList<T> list, T item)
            where T : class
        {
            ArgumentNullException.ThrowIfNull(grid);
            ArgumentNullException.ThrowIfNull(list);
            ArgumentNullException.ThrowIfNull(item);

            int index = grid.IndexOfRow(list, grid.Row);
            grid.BeginUpdate();
            try
            {
                list.Insert(index < 0 ? list.Count : index, item);
            }
            finally
            {
                grid.EndUpdate();
            }

            int newRow = grid.RowOf(item);
            if (newRow >= 0)
            {
                grid.Row = newRow;
                grid.ShowCell(newRow, Math.Max(grid.Col, grid.Cols.Fixed));
            }
        }

        /// <summary>
        /// Заменяет запись в списке и обновляет в гриде только её строку.
        /// Строка сохраняет статус текущей и отмеченной.
        /// </summary>
        public static void ReplaceItem<T>(this SmartLib.SmartGrid grid, BindingList<T> list, T oldItem, T newItem)
            where T : class
        {
            ArgumentNullException.ThrowIfNull(grid);
            ArgumentNullException.ThrowIfNull(list);
            ArgumentNullException.ThrowIfNull(oldItem);
            ArgumentNullException.ThrowIfNull(newItem);

            int index = GridBinding.IndexOfItem(list, oldItem);
            if (index < 0) return;

            grid.BeginUpdate();
            try
            {
                list[index] = newItem;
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

            T? current = grid.ItemAt<T>(grid.Row);
            int currentRow = grid.Row;

            grid.BeginUpdate();
            try
            {
                for (int i = list.Count - 1; i >= 0; i--)
                {
                    if (toRemove.Contains(list[i]))
                        list.RemoveAt(i);
                }

                int newCurrentRow = current != null && !toRemove.Contains(current)
                    ? grid.RowOf(current)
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
    }
}
