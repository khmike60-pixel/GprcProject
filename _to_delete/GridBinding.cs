using System.Collections.ObjectModel;
using System.Collections.Specialized;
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
    ///   * Привязка — grid.BindList(список): полное обновление, только для загрузки и кнопки «Обновить».
    ///     Сортировка пользователя при этом сохраняется.
    ///   * После добавления, правки и удаления меняется только сам список (BindingList), грид обновляет
    ///     одну строку. Сортировка при этом НЕ повторяется: новая строка встаёт перед текущей
    ///     (SmartGridCrud.InsertBeforeCurrent), изменённая остаётся на своём месте, удалённая исчезает.
    ///     Снова упорядочить строки — «Обновить» или щелчок по заголовку колонки.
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
            ListSortDescriptionCollection? sort = null;
            if (bindings.TryGetValue(grid, out IDisposable? previous))
            {
                sort = (previous as Binding<T>)?.Sort;
                bindings.Remove(grid);
                previous.Dispose();
            }
            bindings.Add(grid, new Binding<T>(grid, items, sort));
        }

        /// <summary>
        /// Много изменений списка подряд: пометки и текущая запись восстанавливаются один раз, в конце
        /// (иначе — после каждого изменения, на сотнях строк это заметно).
        /// </summary>
        public static void Batch(this SmartGrid grid, Action changes)
        {
            if (bindings.TryGetValue(grid, out IDisposable? binding) && binding is IBatch batch) batch.Batch(changes);
            else changes();
        }

        private interface IBatch
        {
            void Batch(Action changes);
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
        private sealed class Binding<T> : IDisposable, IBatch where T : class
        {
            private readonly SmartGrid grid;
            private readonly BindingList<T>? list;
            // C1DataCollection следит за ObservableCollection, а изменений BindingList не видит — поэтому копия.
            // Порядок source — это порядок строк в гриде.
            private readonly ShownRows<T> source;
            private readonly SortedOnRequest<T> sorted;
            private readonly List<T> order;     // порядок списка: по нему индекс из события переводится в запись
            private readonly C1DataCollectionBindingList bound;
            private bool syncing;
            private bool disposed;
            private List<T>? sortMarked;        // что было помечено перед сортировкой; null — сортировки не было
            private T? sortCurrent;
            private bool batching;              // пакет изменений: что было помечено и текущим до него
            private List<T> batchMarked = new();
            private T? batchCurrent;

            public Binding(SmartGrid grid, IEnumerable<T>? items, ListSortDescriptionCollection? sort)
            {
                this.grid = grid;
                list = items as BindingList<T>;
                order = new List<T>(items ?? Enumerable.Empty<T>());
                source = new ShownRows<T>(order);
                sorted = new SortedOnRequest<T>(source, order);
                bound = new C1DataCollectionBindingList(sorted!);
                if (sort != null) bound.ApplySort(sort);        // обновление данных сортировку не сбрасывает

                grid.SelectedRows?.Clear();
                bound.ListChanged += OnBoundChanged;
                grid.BeforeSort += OnBeforeSort;
                if (list != null) list.ListChanged += OnListChanged;
                grid.DataSource = bound;
            }

            /// <summary>Включённая сортировка; null — нет.</summary>
            public ListSortDescriptionCollection? Sort =>
                bound.IsSorted && bound.SortDescriptions is { Count: > 0 } sort ? sort : null;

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

                T? current = batching ? batchCurrent : grid.ItemAt<T>(grid.Row);
                List<T> marked = batching ? batchMarked : grid.MarkedItems<T>();

                syncing = true;
                try
                {
                    switch (e.ListChangedType)
                    {
                        case ListChangedType.ItemAdded:
                            // Место в гриде — перед той же записью, что и в списке, независимо от сортировки
                            T added = list![e.NewIndex];
                            T? next = e.NewIndex < order.Count ? order[e.NewIndex] : null;
                            order.Insert(e.NewIndex, added);
                            source.Insert(next == null ? source.Count : IndexOfItem(source, next), added);
                            break;
                        case ListChangedType.ItemDeleted:
                            T deleted = order[e.NewIndex];
                            // Сначала курсор уводится с удаляемой строки: иначе SmartGrid выбирает строку
                            // по старому номеру и падает при перерисовке
                            if (ReferenceEquals(current, deleted)) current = LeaveRow(grid.Row);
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

                            source[IndexOfItem(source, old)] = replacement;     // строка остаётся на своём месте
                            break;
                        case ListChangedType.ItemMoved:
                        case ListChangedType.Reset:
                            order.Clear();
                            order.AddRange(list!);
                            sorted.Sort();          // полное обновление — заново по включённой сортировке
                            break;
                        default:
                            return;
                    }
                }
                finally
                {
                    syncing = false;
                }

                if (batching)
                {
                    batchCurrent = current;
                    return;
                }
                RestoreCurrent(current);
                if (marked.Count > 0) RestoreMarks(marked);
            }

            public void Batch(Action changes)
            {
                if (batching)
                {
                    changes();
                    return;
                }
                batchCurrent = grid.ItemAt<T>(grid.Row);
                batchMarked = grid.MarkedItems<T>();
                batching = true;
                try
                {
                    changes();
                }
                finally
                {
                    batching = false;
                    RestoreCurrent(batchCurrent);
                    if (batchMarked.Count > 0) RestoreMarks(batchMarked);
                    batchCurrent = null;
                    batchMarked = new List<T>();
                }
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
                    sortMarked = null;
                    RestoreCurrent(current);
                    if (marked.Count > 0) RestoreMarks(marked);
                }));
            }

            /// <summary>Переводит курсор со строки row на соседнюю (следующую, иначе предыдущую); null — соседних нет.</summary>
            private T? LeaveRow(int row)
            {
                foreach (int neighbour in new[] { row + 1, row - 1 })
                    if (grid.ItemAt<T>(neighbour) is { } item)
                    {
                        grid.Row = neighbour;
                        return item;
                    }
                return null;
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

        /// <summary>Строки в порядке показа; порядок целиком меняется одним уведомлением.</summary>
        private sealed class ShownRows<T> : ObservableCollection<T> where T : class
        {
            public ShownRows(IEnumerable<T> items) : base(items) { }

            public void Show(IEnumerable<T> items)
            {
                List<T> rows = items.ToList();
                Items.Clear();
                foreach (T item in rows) Items.Add(item);
                OnCollectionChanged(new NotifyCollectionChangedEventArgs(NotifyCollectionChangedAction.Reset));
            }
        }

        /// <summary>
        /// Коллекция, которая сортирует строки один раз — по запросу (заголовок колонки, «Обновить»).
        /// Сама C1DataCollection держит сортировку постоянно и после каждой правки переставляет строку.
        /// </summary>
        private sealed class SortedOnRequest<T> : C1DataCollection<T>, ISupportSorting where T : class
        {
            private readonly ShownRows<T> rows;
            private readonly IReadOnlyList<T> listOrder;        // порядок без сортировки
            private IReadOnlyList<SortDescription> sort = Array.Empty<SortDescription>();
            private EventHandler? sortChanged;

            public SortedOnRequest(ShownRows<T> rows, IReadOnlyList<T> listOrder) : base(rows)
            {
                this.rows = rows;
                this.listOrder = listOrder;
            }

            IReadOnlyList<SortDescription> ISupportSorting.SortDescriptions => sort;

            event EventHandler? ISupportSorting.SortChanged
            {
                add => sortChanged += value;
                remove => sortChanged -= value;
            }

            bool ISupportSorting.CanSort(params SortDescription[] sortDescriptions) => true;

            Task ISupportSorting.SortAsync(SortDescription[] sortDescriptions, CancellationToken cancellationToken)
            {
                sort = sortDescriptions?.ToArray() ?? Array.Empty<SortDescription>();
                Sort();
                sortChanged?.Invoke(this, EventArgs.Empty);
                return Task.CompletedTask;
            }

            /// <summary>Упорядочивает строки по включённой сортировке, без неё — в порядке списка.</summary>
            public void Sort()
            {
                IOrderedEnumerable<T>? sorted = null;
                foreach (SortDescription description in sort)
                {
                    string path = description.SortPath;
                    bool descending = description.Direction == SortDirection.Descending;
                    if (sorted == null)
                        sorted = descending
                            ? listOrder.OrderByDescending(x => ValueOf(x, path), ValueComparer.Instance)
                            : listOrder.OrderBy(x => ValueOf(x, path), ValueComparer.Instance);
                    else
                        sorted = descending
                            ? sorted.ThenByDescending(x => ValueOf(x, path), ValueComparer.Instance)
                            : sorted.ThenBy(x => ValueOf(x, path), ValueComparer.Instance);
                }
                rows.Show((IEnumerable<T>?)sorted ?? listOrder);
            }

            private static object? ValueOf(object? item, string path)
            {
                foreach (string name in path.Split('.'))
                {
                    if (item == null) return null;
                    item = TypeDescriptor.GetProperties(item)[name]?.GetValue(item);
                }
                return item;
            }
        }

        /// <summary>Сравнение значений колонки: пустые — первыми, строки — по правилам языка.</summary>
        private sealed class ValueComparer : IComparer<object?>
        {
            public static readonly ValueComparer Instance = new();

            public int Compare(object? x, object? y)
            {
                if (ReferenceEquals(x, y)) return 0;
                if (x == null) return -1;
                if (y == null) return 1;
                if (x is not string && x is IComparable comparable && x.GetType() == y.GetType())
                    return comparable.CompareTo(y);
                return string.Compare(x.ToString(), y.ToString(), StringComparison.CurrentCultureIgnoreCase);
            }
        }
    }
}
