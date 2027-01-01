using C1.Win.FlexGrid;
using GrpcCommonNet.Library.Common;
using GrpcWinForms.Objects.WhDocuments.Models;
using System.ComponentModel;
using GrpcWinForms.Objects.WhStock.Models;
using GrpcWinForms.Objects.WhStock.Views;
using GrpcWinForms.Models;

namespace GrpcWinForms.Objects.WhDocuments.WhDocumentView.Controls
{
    /// <summary>
    /// Строки складского документа. Сам грид ничего не сохраняет: он сообщает о добавлении, изменении
    /// и удалении строк событиями, а презентер формы сразу сохраняет их на сервере и показывает
    /// строки, перечитанные из БД (SetLines): в гриде обновляются только изменившиеся.
    /// «Новая строка» — выбор товаров из каталога (можно несколько помеченных сразу);
    /// наименование, кол-во, цена и % НДС правятся в ячейках, суммы пересчитываются.
    /// Он же — нижняя панель списка документов: только просмотр, без кнопок (ShowToolbar = false).
    /// </summary>
    public partial class ProductsGrid : UserControl
    {
        private BindingList<WhDocumentLineRow> rows = new();
        private bool readOnly;
        private object? valueBeforeEdit;
        private LinePlaceMode placeMode;
        private bool placesEditable;
        private bool showToolbar = true;
        private List<Location> places = new();             // места хранения склада для выбора в колонке места
        private bool placeRequired;                        // место обязательно: пустого в списке выбора нет

        /// <summary>Колонки мест хранения (привязаны к WhDocumentLineRow.PlaceFromId / PlaceToId).</summary>
        private const string PlaceFromColumn = "PlaceFromId";
        private const string PlaceToColumn = "PlaceToId";

        /// <summary>
        /// Какое место хранения показывать в строках: место отбора (ордера отгрузки, списания,
        /// отгрузки на другой склад), место приёмки (ордера приёма, оприходования, приёма с другого склада) или никакое.
        /// </summary>
        [Browsable(false), DesignerSerializationVisibility(DesignerSerializationVisibility.Hidden)]
        public LinePlaceMode PlaceMode
        {
            get => placeMode;
            set
            {
                placeMode = value;
                if (grid.Cols.Contains(PlaceFromColumn)) grid.Cols[PlaceFromColumn].Visible = value == LinePlaceMode.From;
                if (grid.Cols.Contains(PlaceToColumn)) grid.Cols[PlaceToColumn].Visible = value == LinePlaceMode.To;
                ApplyReadOnly();
            }
        }

        /// <summary>
        /// Место хранения в строках можно менять, даже когда остальные ячейки только для чтения
        /// (ордер до исполнения: места указывает кладовщик).
        /// </summary>
        [Browsable(false), DesignerSerializationVisibility(DesignerSerializationVisibility.Hidden)]
        public bool PlacesEditable
        {
            get => placesEditable;
            set
            {
                placesEditable = value;
                ApplyReadOnly();
            }
        }

        /// <summary>Откуда выбирать товар (дата и склад документа); спрашивается при каждом выборе.</summary>
        [Browsable(false), DesignerSerializationVisibility(DesignerSerializationVisibility.Hidden)]
        public Func<StockSelection>? SelectionSource { get; set; }

        /// <summary>Есть просмотр остатков. Без него товар в документ не добавить: он выбирается из остатков.</summary>
        [Browsable(false), DesignerSerializationVisibility(DesignerSerializationVisibility.Hidden)]
        public bool StockAllowed
        {
            get => stockAllowed;
            set
            {
                stockAllowed = value;
                btnNew.ToolTipText = value ? "Добавить товар из остатков" : "Добавить товар: нужно право «Просмотр» на «Остатки»";
                ApplyReadOnly();
            }
        }

        private bool stockAllowed;

        /// <summary>Добавить строки (выбранные товары или копия строки); номер строки 0 — в конец документа.</summary>
        public event EventHandler<LinesEventArgs>? AddRequested;

        /// <summary>Строка изменена в ячейке (значения уже пересчитаны).</summary>
        public event EventHandler<LineEditedEventArgs>? LineEdited;

        /// <summary>Массовое изменение помеченных строк (пользователь подтвердил; значения уже пересчитаны).</summary>
        public event EventHandler<LinesEditedEventArgs>? LinesEdited;

        /// <summary>Удалить строки (пользователь подтвердил).</summary>
        public event EventHandler<LinesEventArgs>? DeleteRequested;

        /// <summary>«Обновить»: перечитать строки документа и показать их заново (с сортировкой).</summary>
        public event EventHandler? RefreshRequested;

        /// <summary>Только просмотр: документ ещё не создан или не в статусе DRAFT.</summary>
        [Browsable(false), DesignerSerializationVisibility(DesignerSerializationVisibility.Hidden)]
        public bool ReadOnly
        {
            get => readOnly;
            set
            {
                readOnly = value;
                ApplyReadOnly();
            }
        }

        /// <summary>Показывать кнопки над гридом (в списке документов они не нужны).</summary>
        [DefaultValue(true)]
        public bool ShowToolbar
        {
            get => showToolbar;
            set
            {
                showToolbar = value;
                toolStrip1.Visible = value;
            }
        }

        public ProductsGrid()
        {
            InitializeComponent();
            if (LicenseManager.UsageMode == LicenseUsageMode.Designtime) return;
            Setup();
        }

        private void Setup()
        {
            grid.AutoGenerateColumns = false;
            grid.AllowEditing = true;

            // Колонки (заданы в дизайнере) привязываются к свойствам WhDocumentLineRow по имени
            string[] names = { "...", "Order", "Name", "Article", "Unit", "Quantity", "Price", "Amount", "VatPrc", "SumVat", "Sum" };
            for (int c = 0; c < names.Length && c < grid.Cols.Count; c++)
                grid.Cols[c].Name = names[c];

            string[] editable = { "Name", "Quantity", "Price", "VatPrc" };
            for (int c = 1; c < grid.Cols.Count; c++)
                grid.Cols[c].AllowEditing = editable.Contains(grid.Cols[c].Name);

            AddPlaceColumn(PlaceFromColumn, "Место отбора");
            AddPlaceColumn(PlaceToColumn, "Место приёмки");

            grid.BindList(rows);
            grid.StartEdit += (s, e) => valueBeforeEdit = grid[e.Row, e.Col];
            grid.ValidateEdit += Grid_ValidateEdit;
            grid.AfterEdit += Grid_AfterEdit;

            // Правая кнопка → «Массовое изменение»; доступно только в колонках, которые сейчас можно править
            grid.MassEditColumns = new[] { PlaceFromColumn, PlaceToColumn, "Price", "VatPrc" };
            grid.MassEdit += Grid_MassEdit;
            grid.ZeroVisibleColumns = new[] { "VatPrc" };           // НДС 0 % — значимая ставка

            btnNew.Click += (s, e) => AddFromStock();
            btnDuplicate.Click += (s, e) => DuplicateCurrent();
            btnEdit.Click += (s, e) => EditCurrent();
            btnDelete.Click += (s, e) => DeleteMarked();
            btnRefresh.Click += (s, e) => RefreshRequested?.Invoke(this, EventArgs.Empty);
        }

        #region Данные

        /// <summary>
        /// Показывает строки (копии). Тот же документ — обновляются только отличия: изменённая строка
        /// остаётся на своём месте, новая встаёт перед текущей, удалённая убирается. Другой документ или
        /// full = true («Обновить») — список показывается заново, по сортировке или по номеру строки.
        /// </summary>
        public void SetLines(IEnumerable<WhDocumentLine>? lines, bool full = false)
        {
            List<WhDocumentLine> list = (lines ?? Enumerable.Empty<WhDocumentLine>()).OrderBy(l => l.Order).ToList();
            if (list.Count == 0 && rows.Count == 0) return;

            // Id строк не повторяются в разных документах: есть общая строка — документ тот же
            var shown = rows.Select(r => r.Line.Id).Where(id => id > 0).ToHashSet();
            if (!full && list.Any(l => shown.Contains(l.Id)))
                UpdateLines(list, shown);
            else
                ShowAllLines(list);
        }

        /// <summary>Обновляет в гриде только отличающиеся строки.</summary>
        private void UpdateLines(List<WhDocumentLine> list, HashSet<int> shown)
        {
            var saved = list.ToDictionary(l => l.Id);

            grid.RemoveItems(rows, rows.Where(r => !saved.ContainsKey(r.Line.Id)).ToList());

            grid.ReplaceItems(rows, rows
                .Where(r => !r.Line.Equals(saved[r.Line.Id]))
                .Select(r => (r, new WhDocumentLineRow(saved[r.Line.Id].Clone())))
                .ToList());

            // С последней: каждая встаёт перед текущей, и порядок новых строк сохраняется
            foreach (WhDocumentLine line in list.Where(l => !shown.Contains(l.Id)).Reverse())
                grid.InsertBeforeCurrent(rows, new WhDocumentLineRow(line.Clone()));

            UpdatePlaceMaps();
        }

        /// <summary>Показывает список заново; текущая строка и колонка по возможности сохраняются.</summary>
        private void ShowAllLines(List<WhDocumentLine> list)
        {
            int row = grid.Row, col = grid.Col;
            int lineId = CurrentRow?.Line.Id ?? 0;
            rows = new BindingList<WhDocumentLineRow>(list.Select(l => new WhDocumentLineRow(l.Clone())).ToList());
            grid.BindList(rows);
            UpdatePlaceMaps();                                  // места строк могут быть вне загруженного списка

            if (rows.Count == 0) return;
            // Порядок строк мог быть другим (сортировка): ищем прежнюю строку по id, иначе — то же место
            int sameLine = lineId > 0 ? grid.RowOf(rows.FirstOrDefault(r => r.Line.Id == lineId)) : -1;
            if (sameLine >= 0) row = sameLine;
            row = Math.Clamp(row, grid.Rows.Fixed, grid.Rows.Fixed + rows.Count - 1);
            col = Math.Clamp(col, grid.Cols.Fixed, grid.Cols.Count - 1);
            grid.Select(row, col);
        }

        /// <summary>Места хранения склада для выбора в колонке места (тип 3; показываются как «A-C-1  Полка»).</summary>
        /// <param name="warehouse">Место обязательно (ордера приёма): вместо пустого места — сам склад.</param>
        public void SetPlaces(IEnumerable<Location>? list, Location? warehouse = null)
        {
            places = (list ?? Enumerable.Empty<Location>()).Where(p => p.Type == LocationType.LocationStorage).ToList();
            placeRequired = warehouse != null && warehouse.Id > 0;
            if (placeRequired) places.Insert(0, warehouse!);
            UpdatePlaceMaps();
        }

        #endregion

        #region Кнопки

        /// <summary>
        /// Выбор товаров из остатков; каждая выбранная строка (товар и место) — новая строка документа.
        /// Место подставляется, если оно показано в строках этого документа и относится к его складу.
        /// </summary>
        private void AddFromStock()
        {
            if (readOnly || !stockAllowed) return;
            try
            {
                StockSelection source = SelectionSource?.Invoke() ?? new StockSelection(DateTime.Today, 0, false);
                List<WhStockRow> products;
                using (var form = new WhStockForm { StartPosition = FormStartPosition.CenterParent })
                {
                    form.SetupSelection(source.Date, source.WarehouseId, source.OnlyPresent);
                    if (form.ShowDialog(FindForm()) != DialogResult.OK) return;
                    products = form.SelectedProducts;
                }

                var lines = products.Select(p =>
                {
                    WhDocumentLineRow row = WhDocumentLineRow.FromStock(p);
                    bool hasPlace = p.LocationId > 0 && p.LocationId != p.WarehouseId && p.WarehouseId == source.WarehouseId;
                    if (hasPlace && placeMode == LinePlaceMode.From) row.PlaceFromId = p.LocationId;
                    if (hasPlace && placeMode == LinePlaceMode.To) row.PlaceToId = p.LocationId;
                    return row.Line;
                }).ToList();

                if (lines.Count > 0) AddRequested?.Invoke(this, new LinesEventArgs(lines));
            }
            catch (Exception ex)
            {
                ShowError("Ошибка при добавлении строк: " + ex.Message);
            }
        }

        /// <summary>Копия текущей строки: номер — последний в документе, в гриде — перед текущей.</summary>
        private void DuplicateCurrent()
        {
            if (readOnly) return;
            WhDocumentLineRow? current = CurrentRow;
            if (current == null) { ShowError("Выберите строку."); return; }

            WhDocumentLine copy = current.Copy().Line;
            copy.Order = 0;
            AddRequested?.Invoke(this, new LinesEventArgs(new[] { copy }));
        }

        /// <summary>Начинает правку кол-ва в текущей строке.</summary>
        private void EditCurrent()
        {
            if (readOnly || CurrentRow == null) return;
            int col = grid.Cols.Contains("Quantity") ? grid.Cols["Quantity"].Index : grid.Col;
            grid.Select(grid.Row, col);
            grid.StartEditing(grid.Row, col);
        }

        /// <summary>Удаляет помеченные строки, а если пометок нет — текущую.</summary>
        private void DeleteMarked()
        {
            if (readOnly) return;

            var marked = new List<WhDocumentLineRow>();
            if (grid.SelectedRows != null)
                foreach (int r in grid.SelectedRows)
                    if (r >= grid.Rows.Fixed && r < grid.Rows.Count && grid.ItemAt<WhDocumentLineRow>(r) is { } row)
                        marked.Add(row);
            if (marked.Count == 0 && CurrentRow != null) marked.Add(CurrentRow);
            if (marked.Count == 0) { ShowError("Выберите или пометьте строки."); return; }

            string question = marked.Count == 1
                ? $"Удалить строку «{marked[0].Name}»?"
                : $"Удалить помеченные строки ({marked.Count})?";
            if (MessageBox.Show(FindForm(), question, "Удаление строк", MessageBoxButtons.YesNo, MessageBoxIcon.Question) != DialogResult.Yes)
                return;

            DeleteRequested?.Invoke(this, new LinesEventArgs(marked.Select(r => r.Line.Clone()).ToList()));
        }

        #endregion

        #region Правка в ячейках

        private void Grid_AfterEdit(object? sender, RowColEventArgs e)
        {
            if (e.Row < grid.Rows.Fixed || grid.ItemAt<WhDocumentLineRow>(e.Row) is not { } row) return;
            if (Equals(valueBeforeEdit, grid[e.Row, e.Col])) return;           // значение не изменилось

            string[]? fields = FieldsOf(grid.Cols[e.Col].Name);
            if (fields != null) LineEdited?.Invoke(this, new LineEditedEventArgs(row.Line.Clone(), fields));
        }

        /// <summary>Поля строки, которые меняет колонка (имена как в proto WhDocumentLine); null — колонка не сохраняется.</summary>
        private static string[]? FieldsOf(string column) => column switch
        {
            PlaceFromColumn => new[] { "place_from" },
            PlaceToColumn => new[] { "place_to" },
            "Name" => new[] { "name" },
            "Quantity" or "Price" or "VatPrc" => GrpcWinForms.Objects.WhDocuments.Repositories.WhDocumentsRepository.LineAmountFields,
            _ => null
        };

        /// <summary>Устанавливает значение в помеченных строках; строки, где оно уже стоит, не сохраняются.</summary>
        private void Grid_MassEdit(object? sender, SmartLib.MassEditEventArgs e)
        {
            string column = e.Column.Name;
            string[]? fields = FieldsOf(column);
            if (fields == null) return;

            var lines = new List<WhDocumentLine>();
            foreach (int r in e.Rows)
            {
                if (grid.ItemAt<WhDocumentLineRow>(r) is not { } row) continue;
                var copy = new WhDocumentLineRow(row.Line.Clone());
                bool changed;
                switch (column)
                {
                    case PlaceFromColumn:
                        copy.PlaceFromId = Convert.ToInt32(e.Value ?? 0);
                        changed = copy.PlaceFromId != row.PlaceFromId;
                        break;
                    case PlaceToColumn:
                        copy.PlaceToId = Convert.ToInt32(e.Value ?? 0);
                        changed = copy.PlaceToId != row.PlaceToId;
                        break;
                    case "Price":
                        copy.Price = Convert.ToDecimal(e.Value ?? 0m);
                        changed = copy.Price != row.Price;
                        break;
                    case "VatPrc":
                        copy.VatPrc = Convert.ToDecimal(e.Value ?? 0m);
                        changed = copy.VatPrc != row.VatPrc;
                        break;
                    default:
                        return;
                }
                if (changed) lines.Add(copy.Line);
            }
            if (lines.Count > 0) LinesEdited?.Invoke(this, new LinesEditedEventArgs(lines, fields));
        }

        /// <summary>Неверное значение (отрицательное кол-во, % НДС вне 0..100) — правка отменяется с сообщением.</summary>
        private void Grid_ValidateEdit(object? sender, ValidateEditEventArgs e)
        {
            string name = grid.Cols[e.Col].Name;
            if (name is not ("Quantity" or "Price" or "VatPrc")) return;

            string text = grid.Editor?.Text ?? string.Empty;
            if (!TryParseNumber(text, out decimal value))
            {
                ShowError("Введите число.");
                e.Cancel = true;
                return;
            }
            string? error = name switch
            {
                "Quantity" when value < 0 => "Количество не может быть отрицательным.",
                "Price" when value < 0 => "Цена не может быть отрицательной.",
                "VatPrc" when value < 0 || value >= 100 => "Процент НДС — от 0 до 100.",
                _ => null
            };
            if (error != null)
            {
                ShowError(error);
                e.Cancel = true;
            }
        }

        #endregion

        #region Внутренние методы

        private WhDocumentLineRow? CurrentRow =>
            grid.Row >= grid.Rows.Fixed && grid.Row < grid.Rows.Count
                ? grid.ItemAt<WhDocumentLineRow>(grid.Row)
                : null;

        /// <summary>Число в текущей культуре; разделитель дроби — точка или запятая.</summary>
        private static bool TryParseNumber(string text, out decimal value)
        {
            var culture = System.Globalization.CultureInfo.CurrentCulture;
            string separator = culture.NumberFormat.NumberDecimalSeparator;
            string normalized = text.Replace(" ", "").Replace("\u00A0", "").Replace(".", separator).Replace(",", separator);
            return decimal.TryParse(normalized, System.Globalization.NumberStyles.Number, culture, out value);
        }

        private static readonly string[] EditableColumns = { "Name", "Quantity", "Price", "VatPrc" };

        /// <summary>
        /// Только чтение — все ячейки, кроме колонки места, если её можно менять (PlacesEditable).
        /// </summary>
        private void ApplyReadOnly()
        {
            string? placeColumn = placeMode switch
            {
                LinePlaceMode.From => PlaceFromColumn,
                LinePlaceMode.To => PlaceToColumn,
                _ => null
            };
            bool placeEditable = placeColumn != null && (placesEditable || !readOnly);

            grid.AllowEditing = !readOnly || placeEditable;
            for (int c = grid.Cols.Fixed; c < grid.Cols.Count; c++)
            {
                string name = grid.Cols[c].Name;
                grid.Cols[c].AllowEditing = name == placeColumn
                    ? placeEditable
                    : !readOnly && EditableColumns.Contains(name);
            }
            btnNew.Enabled = !readOnly && stockAllowed;
            btnDuplicate.Enabled = btnEdit.Enabled = btnDelete.Enabled = !readOnly;
        }

        /// <summary>Колонка места хранения: выбор из списка мест (DataMap), по умолчанию скрыта.</summary>
        private void AddPlaceColumn(string name, string caption)
        {
            if (grid.Cols.Contains(name)) return;
            Column column = grid.Cols.Add();
            column.Name = name;
            column.Caption = caption;
            column.DataType = typeof(int);
            column.Width = 200;
            column.TextAlign = TextAlignEnum.LeftCenter;
            column.Visible = false;
        }

        /// <summary>
        /// Списки выбора колонок мест: «без места», места склада и места, уже указанные в строках
        /// (например, у строки, скопированной из другого документа).
        /// </summary>
        private void UpdatePlaceMaps()
        {
            SetPlaceMap(PlaceFromColumn, rows.Select(r => r.Line.PlaceFrom));
            SetPlaceMap(PlaceToColumn, rows.Select(r => r.Line.PlaceTo));
        }

        private void SetPlaceMap(string columnName, IEnumerable<Location?> linePlaces)
        {
            if (!grid.Cols.Contains(columnName)) return;
            linePlaces = linePlaces.ToList();
            var map = new System.Collections.Specialized.ListDictionary();
            // Пустое место; если место обязательно — только пока оно есть в строках (иначе в ячейке был бы «0»)
            if (!placeRequired || linePlaces.Any(p => p == null || p.Id <= 0)) map.Add(0, string.Empty);
            foreach (Location place in places.Concat(linePlaces.Where(p => p != null && p.Id > 0).Select(p => p!)))
                if (!map.Contains(place.Id)) map.Add(place.Id, PlaceText(place));
            // Список не изменился — колонку не трогаем (замена DataMap перерисовывает весь грид)
            if (grid.Cols[columnName].DataMap is System.Collections.IDictionary old && old.Count == map.Count
                && map.Keys.Cast<object>().All(id => old.Contains(id) && Equals(old[id], map[id]))) return;
            grid.Cols[columnName].DataMap = map;
        }

        /// <summary>«A-C-1  Верхняя полка»; без обозначения — только наименование.</summary>
        private static string PlaceText(Location place) =>
            string.IsNullOrEmpty(place.Codes) ? place.Name : $"{place.Codes}  {place.Name}";

        private void ShowError(string text) => MessageBox.Show(FindForm(), text, "Строки документа");

        #endregion
    }


    /// <summary>Отбор при выборе товара из остатков: период — от даты документа, первым открывается его склад.</summary>
    /// <param name="OnlyPresent">Только товары с остатком (расход); для прихода — весь каталог.</param>
    public sealed record StockSelection(DateTime Date, int WarehouseId, bool OnlyPresent);

    /// <summary>Какое место хранения показывать и выбирать в строках документа.</summary>
    public enum LinePlaceMode
    {
        /// <summary>Не показывать.</summary>
        None,
        /// <summary>Место отбора (склад-отправитель).</summary>
        From,
        /// <summary>Место приёмки (склад-получатель).</summary>
        To
    }

    /// <summary>Место хранения в строках по виду документа — одно правило для формы документа и для списка.</summary>
    public static class LinePlaceModes
    {
        /// <summary>
        /// Место отбора — в заявках на отгрузку и бронь, ордерах отгрузки, списания и отгрузки на другой склад;
        /// приёмки — в ордерах приёма, оприходования и приёма с другого склада; в заявке на поступление и акте — нет.
        /// </summary>
        /// <param name="typeCode">Код представления (ордера), а если его нет — типа документа.</param>
        public static LinePlaceMode Of(string? typeCode) => typeCode switch
        {
            "Request_Shipment" or "Request_Reserve" or "Order_Output" or "Order_Reserve" or "Order_WriteOff" or "Order_TransferOut" => LinePlaceMode.From,
            "Order_Input" or "Order_Surplus" or "Order_TransferIn" => LinePlaceMode.To,
            _ => LinePlaceMode.None
        };
    }

    /// <summary>Строки документа для события грида (новые строки или строки к удалению).</summary>
    public class LinesEventArgs : EventArgs
    {
        public IReadOnlyList<WhDocumentLine> Lines { get; }
        public LinesEventArgs(IReadOnlyList<WhDocumentLine> lines) => Lines = lines;
    }



    /// <summary>Изменённая в ячейке строка и изменённые поля (имена как в proto WhDocumentLine).</summary>
    public class LineEditedEventArgs : EventArgs
    {
        public WhDocumentLine Line { get; }
        public IReadOnlyList<string> Fields { get; }
        public LineEditedEventArgs(WhDocumentLine line, IReadOnlyList<string> fields)
        {
            Line = line;
            Fields = fields;
        }
    }

    /// <summary>Строки, изменённые массово, и изменённые поля (имена как в proto WhDocumentLine).</summary>
    public class LinesEditedEventArgs : EventArgs
    {
        public IReadOnlyList<WhDocumentLine> Lines { get; }
        public IReadOnlyList<string> Fields { get; }
        public LinesEditedEventArgs(IReadOnlyList<WhDocumentLine> lines, IReadOnlyList<string> fields)
        {
            Lines = lines;
            Fields = fields;
        }
    }
}
