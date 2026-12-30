using System.Collections.ObjectModel;
using System.ComponentModel;
using System.Runtime.CompilerServices;
using C1.DataCollection;
using C1.DataCollection.BindingList;
using C1.Win.FlexGrid;
using SmartLib;

// Пространство имён корневое: методы видны во всех формах без using
namespace GrpcWinForms
{
    /// <summary>
    /// Общее правило: все гриды, кроме древовидных, привязываются через C1DataCollectionBindingList —
    /// с обычным BindingList не работает сортировка по заголовку колонки.
    ///   * Привязка — grid.BindList(список). Если это BindingList, его изменения (добавление, замена,
    ///     удаление) сразу видны в гриде и при включённой сортировке.
    ///   * Запись строки — только grid.ItemAt&lt;T&gt;(row): Rows[row].DataSource — обёртка, а не запись.
    ///   * Номер строки грида не равен номеру записи в списке (сортировка). Индекс в списке — grid.IndexOfRow(список, row).
    ///   * Пометки и текущая строка при сортировке остаются на своих записях.
    /// </summary>
    public static class GridBinding
    {
        private static readonly ConditionalWeakTable<SmartGrid, IDisposable> bindings = new();

        /// <summary>Привязывает список к гриду; прежняя привязка и пометки снимаются.</summary>
        public static void BindList<T>(this SmartGrid grid, IEnumerable<T>? items) where T : class
        {
            ArgumentNullException.ThrowIfNull(grid);
            if (bindings.TryGetValue(grid, out IDisposable? previous))
            {
                bindings.Remove(grid);
                previous.Dispose();
            }
            bindings.Add(grid, new Binding<T>(grid, items));
        }

        /// <summary>Запись в строке грида; null — заголовок, итоги или номер вне грида.</summary>
        public static T? ItemAt<T>(this SmartGrid grid, int row) where T : class => grid.GetModelRow<T>(row);

        /// <summary>Записи помеченных строк.</summary>
        public static List<T> MarkedItems<T>(this SmartGrid grid) where T : class
        {
            var result = new List<T>();
            if (grid.SelectedRows == null) return result;
            foreach (int row in grid.SelectedRows)
                if (grid.ItemAt<T>(row) is { } item) result.Add(item);
            return result;
        }

        /// <summary>Строка грида, в которой показана запись (сравнение по ссылке); -1 — не показана.</summary>
        public static int RowOf<T>(this SmartGrid grid, T? item) where T : class
        {
            if (item == null) return -1;
            for (int row = grid.Rows.Fixed; row < grid.Rows.Count; row++)
                if (ReferenceEquals(grid.ItemAt<T>(row), item)) return row;
            return -1;
        }

        /// <summary>Индекс в списке записи, показанной в строке грида; -1 — нет.</summary>
        public static int IndexOfRow<T>(this SmartGrid grid, IList<T>? list, int row) where T : class =>
            IndexOfItem(list, grid.ItemAt<T>(row));

        /// <summary>Индекс записи в списке по ссылке (у записей protobuf Equals сравнивает значения); -1 — нет.</summary>
        public static int IndexOfItem<T>(IList<T>? list, T? item) where T : class
        {
            if (list == null || item == null) return -1;
            for (int i = 0; i < list.Count; i++)
                if (ReferenceEquals(list[i], item)) return i;
            return -1;
        }

        /// <summary>Связь списка с гридом: переносит изменения списка, сохраняет пометки и текущую запись.</summary>
        private sealed class Binding<T> : IDisposable where T : class
        {
            private readonly SmartGrid grid;
            private readonly BindingList<T>? list;
            // C1DataCollection следит за ObservableCollection, а изменений BindingList не видит — поэтому копия
            private readonly ObservableCollection<T> source;
            private readonly List<T> order;     // порядок списка: по нему индекс из события переводится в запись
            private readonly C1DataCollectionBindingList bound;
            private bool syncing;
            private bool disposed;
            private List<T>? sortMarked;        // что было помечено перед сортировкой; null — сортировки не было
            private T? sortCurrent;

            public Binding(SmartGrid grid, IEnumerable<T>? items)
            {
                this.grid = grid;
                list = items as BindingList<T>;
                order = new List<T>(items ?? Enumerable.Empty<T>());
                source = new ObservableCollection<T>(order);
                bound = new C1DataCollectionBindingList(new C1DataCollection<T>(source));

                grid.SelectedRows?.Clear();
                bound.ListChanged += OnBoundChanged;
                grid.BeforeSort += OnBeforeSort;
                if (list != null) list.ListChanged += OnListChanged;
                grid.DataSource = bound;
            }

            public void Dispose()
            {
                disposed = true;
                if (list != null) list.ListChanged -= OnListChanged;
                grid.BeforeSort -= OnBeforeSort;
                bound.ListChanged -= OnBoundChanged;
            }

            private void OnListChanged(object? sender, ListChangedEventArgs e)
            {
                if (grid.IsDisposed) return;
                if (grid.InvokeRequired) grid.Invoke(new Action(() => Apply(e)));
                else Apply(e);
            }

            private void Apply(ListChangedEventArgs e)
            {
                sortMarked = null;
                sortCurrent = null;

                T? current = grid.ItemAt<T>(grid.Row);
                List<T> marked = grid.MarkedItems<T>();
                bool keepCurrent = false;

                syncing = true;
                try
                {
                    switch (e.ListChangedType)
                    {
                        case ListChangedType.ItemAdded:
                            T added = list![e.NewIndex];
                            order.Insert(e.NewIndex, added);
                            // При сортировке — всегда в конец: иначе C1DataCollection ставит запись,
                            // последнюю по сортировке, не на своё место
                            source.Insert(bound.IsSorted ? source.Count : Math.Min(e.NewIndex, source.Count), added);
                            break;
                        case ListChangedType.ItemDeleted:
                            T deleted = order[e.NewIndex];
                            order.RemoveAt(e.NewIndex);
                            source.RemoveAt(IndexOfItem(source, deleted));
                            break;
                        case ListChangedType.ItemChanged:
                            T old = order[e.NewIndex];
                            T replacement = list![e.NewIndex];
                            order[e.NewIndex] = replacement;
                            if (ReferenceEquals(current, old)) current = replacement;
                            for (int i = 0; i < marked.Count; i++)
                                if (ReferenceEquals(marked[i], old)) marked[i] = replacement;

                            int index = IndexOfItem(source, old);
                            if (bound.IsSorted && !ReferenceEquals(old, replacement))
                            {
                                source.Add(replacement);        // та же причина, что при добавлении
                                source.RemoveAt(index);
                            }
                            else source[index] = replacement;
                            keepCurrent = true;
                            break;
                        case ListChangedType.ItemMoved:
                        case ListChangedType.Reset:
                            order.Clear();
                            order.AddRange(list!);
                            source.Clear();
                            foreach (T item in order) source.Add(item);
                            keepCurrent = true;
                            break;
                        default:
                            return;
                    }
                }
                finally
                {
                    syncing = false;
                }

                if (keepCurrent) RestoreCurrent(current);
                if (marked.Count > 0) RestoreMarks(marked);
            }

            private void OnBeforeSort(object? sender, SortColEventArgs e)
            {
                sortMarked = grid.MarkedItems<T>();
                sortCurrent = grid.ItemAt<T>(grid.Row);
            }

            /// <summary>Порядок строк изменился не из-за списка: сортировка или завершение правки строки.</summary>
            private void OnBoundChanged(object? sender, ListChangedEventArgs e)
            {
                if (syncing || disposed) return;
                if (e.ListChangedType != ListChangedType.Reset)
                {
                    sortMarked = null;                  // правка строки: запомненное перед сортировкой устарело
                    if (e.ListChangedType != ListChangedType.ItemChanged) grid.SelectedRows?.Clear();   // номера строк сдвинулись
                    return;
                }
                if (sortMarked == null || !grid.IsHandleCreated)
                {
                    grid.SelectedRows?.Clear();         // порядок сменился, а чьи это пометки, неизвестно
                    return;
                }

                // Грид перестраивает строки в своём обработчике — восстанавливаем после него
                List<T> marked = sortMarked;
                T? current = sortCurrent;
                grid.BeginInvoke(new Action(() =>
                {
                    if (disposed || !ReferenceEquals(marked, sortMarked)) return;
                    RestoreCurrent(current);
                    if (marked.Count > 0) RestoreMarks(marked);
                }));
            }

            private void RestoreCurrent(T? item)
            {
                int row = grid.RowOf(item);
                if (row >= 0 && row != grid.Row) grid.Row = row;
            }

            private void RestoreMarks(List<T> items)
            {
                if (grid.SelectedRows == null) return;
                var wanted = new HashSet<T>(items, ReferenceEqualityComparer.Instance);
                grid.SelectedRows.Clear();
                for (int row = grid.Rows.Fixed; row < grid.Rows.Count; row++)
                    if (grid.ItemAt<T>(row) is { } item && wanted.Contains(item)) grid.SelectedRows.Add(row);
                grid.Invalidate();
            }
        }
    }
}
