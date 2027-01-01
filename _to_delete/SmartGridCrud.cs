using System.ComponentModel;

namespace GrpcWinForms.Controls
{
    /// <summary>
    /// Общее правило для гридов при CRUD-операциях: данные целиком не перезагружаются,
    /// а обновляется только затронутая строка (полное обновление — только по прямому вызову Refresh).
    /// Грид привязан через GridBinding.BindList: пометки сохраняются по записям. Сортировка не повторяется:
    /// новая строка встаёт перед текущей, изменённая остаётся на своём месте, удалённая убирается.
    /// Снова упорядочить строки — кнопка «Обновить» (или щелчок по заголовку колонки).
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

        /// <summary>Заменяет несколько записей: в гриде обновляются только их строки, место, текущая строка и пометки сохраняются.</summary>
        public static void ReplaceItems<T>(this SmartLib.SmartGrid grid, BindingList<T> list, IReadOnlyCollection<(T Old, T New)> items)
            where T : class
        {
            ArgumentNullException.ThrowIfNull(grid);
            ArgumentNullException.ThrowIfNull(list);
            ArgumentNullException.ThrowIfNull(items);
            if (items.Count == 0) return;

            grid.BeginUpdate();
            try
            {
                grid.Batch(() =>
                {
                    foreach ((T oldItem, T newItem) in items)
                    {
                        int index = GridBinding.IndexOfItem(list, oldItem);
                        if (index >= 0) list[index] = newItem;
                    }
                });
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

            // Удаляются все строки: одно полное обновление вместо событий по каждой
            if (list.All(toRemove.Contains))
            {
                list.RaiseListChangedEvents = false;
                try { list.Clear(); }
                finally { list.RaiseListChangedEvents = true; }
                list.ResetBindings();
                return;
            }

            grid.BeginUpdate();
            try
            {
                // Сначала курсор — на ближайшую остающуюся строку (следующую, иначе предыдущую):
                // тогда он меняется один раз, а не с каждой удаляемой строкой
                if (grid.ItemAt<T>(grid.Row) is { } current && toRemove.Contains(current))
                {
                    int row = Enumerable.Range(grid.Row + 1, Math.Max(0, grid.Rows.Count - grid.Row - 1))
                        .Concat(Enumerable.Range(grid.Rows.Fixed, grid.Row - grid.Rows.Fixed).Reverse())
                        .FirstOrDefault(r => grid.ItemAt<T>(r) is { } item && !toRemove.Contains(item), -1);
                    if (row >= 0) grid.Row = row;
                }

                for (int i = list.Count - 1; i >= 0; i--)
                {
                    if (toRemove.Contains(list[i]))
                        list.RemoveAt(i);
                }
            }
            finally
            {
                grid.EndUpdate();
            }
        }
    }
}
