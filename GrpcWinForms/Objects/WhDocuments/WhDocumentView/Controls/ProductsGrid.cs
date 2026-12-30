using C1.Win.FlexGrid;
using GrpcCommonNet.Library.Common;
using GrpcWinForms.Objects.WhDocuments.Models;
using System.ComponentModel;
using ProductsFormView = GrpcWinForms.Objects.Products.ProductsForm.ProductsForm;
using GrpcWinForms.Models;

namespace GrpcWinForms.Objects.WhDocuments.WhDocumentView.Controls
{
    /// <summary>
    /// Строки складского документа. Сам грид ничего не сохраняет: он сообщает о добавлении, изменении
    /// и удалении строк событиями, а презентер формы сразу сохраняет их на сервере и показывает
    /// строки, перечитанные из БД (SetLines).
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

        /// <summary>Добавить строки (выбранные товары или копия строки); номер строки 0 — в конец документа.</summary>
        public event EventHandler<LinesEventArgs>? AddRequested;

        /// <summary>Строка изменена в ячейке (значения уже пересчитаны).</summary>
        public event EventHandler<LineEditedEventArgs>? LineEdited;

        /// <summary>Удалить строки (пользователь подтвердил).</summary>
        public event EventHandler<LinesEventArgs>? DeleteRequested;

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

            btnNew.Click += (s, e) => AddFromCatalog();
            btnDuplicate.Click += (s, e) => DuplicateCurrent();
            btnEdit.Click += (s, e) => EditCurrent();
            btnDelete.Click += (s, e) => DeleteMarked();
            btnRefresh.Visible = false;
        }

        #region Данные

        /// <summary>Показывает строки (копии); текущая строка и колонка по возможности сохраняются. Порядок — по номеру строки.</summary>
        public void SetLines(IEnumerable<WhDocumentLine>? lines)
        {
            int row = grid.Row, col = grid.Col;
            int lineId = CurrentRow?.Line.Id ?? 0;
            rows = new BindingList<WhDocumentLineRow>(
                (lines ?? Enumerable.Empty<WhDocumentLine>())
                    .OrderBy(l => l.Order)
                    .Select(l => new WhDocumentLineRow(l.Clone()))
                    .ToList());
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
        public void SetPlaces(IEnumerable<Location>? list)
        {
            places = (list ?? Enumerable.Empty<Location>()).Where(p => p.Type == LocationType.LocationStorage).ToList();
            UpdatePlaceMaps();
        }

        #endregion

        #region Кнопки

        /// <summary>Выбор товаров из каталога; каждый выбранный товар — новая строка.</summary>
        private void AddFromCatalog()
        {
            if (readOnly) return;
            try
            {
                List<Product> products;
                using (var form = new ProductsFormView { DialogMode = true, StartPosition = FormStartPosition.CenterParent })
                {
                    if (form.ShowDialog(FindForm()) != DialogResult.OK) return;
                    products = form.SelectedProducts;
                }

                // Единица измерения — из товара (каталог отдаёт её вместе с товаром)
                var lines = products.Select(p => WhDocumentLineRow.FromProduct(p, p.Unit).Line).ToList();

                if (lines.Count > 0) AddRequested?.Invoke(this, new LinesEventArgs(lines));
            }
            catch (Exception ex)
            {
                ShowError("Ошибка при добавлении строк: " + ex.Message);
            }
        }

        /// <summary>Копия текущей строки — новой строкой в конец документа.</summary>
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

            string[]? fields = grid.Cols[e.Col].Name switch
            {
                PlaceFromColumn => new[] { "place_from" },
                PlaceToColumn => new[] { "place_to" },
                "Name" => new[] { "name" },
                "Quantity" or "Price" or "VatPrc" => GrpcWinForms.Objects.WhDocuments.Repositories.WhDocumentsRepository.LineAmountFields,
                _ => null
            };
            if (fields != null) LineEdited?.Invoke(this, new LineEditedEventArgs(row.Line.Clone(), fields));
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
            btnNew.Enabled = btnDuplicate.Enabled = btnEdit.Enabled = btnDelete.Enabled = !readOnly;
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
            var map = new System.Collections.Specialized.ListDictionary { { 0, string.Empty } };
            foreach (Location place in places.Concat(linePlaces.Where(p => p != null && p.Id > 0).Select(p => p!)))
                if (!map.Contains(place.Id)) map.Add(place.Id, PlaceText(place));
            grid.Cols[columnName].DataMap = map;
        }

        /// <summary>«A-C-1  Верхняя полка»; без обозначения — только наименование.</summary>
        private static string PlaceText(Location place) =>
            string.IsNullOrEmpty(place.Codes) ? place.Name : $"{place.Codes}  {place.Name}";

        private void ShowError(string text) => MessageBox.Show(FindForm(), text, "Строки документа");

        #endregion
    }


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
        /// Место отбора — в ордерах отгрузки, списания и отгрузки на другой склад, приёмки — в ордерах приёма,
        /// оприходования и приёма с другого склада; в заявках, брони и акте — нет.
        /// </summary>
        /// <param name="typeCode">Код представления (ордера), а если его нет — типа документа.</param>
        public static LinePlaceMode Of(string? typeCode) => typeCode switch
        {
            "Order_Output" or "Order_WriteOff" or "Order_TransferOut" => LinePlaceMode.From,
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


}
