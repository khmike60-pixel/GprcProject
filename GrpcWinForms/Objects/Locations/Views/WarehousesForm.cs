using GrpcWinForms.Controls.PermissionManager;
using C1.Win.FlexGrid;
using GrpcCommonNet.Library.Common;
using GrpcWinForms.Models;
using GrpcWinForms.Objects.Locations.Models;
using GrpcWinForms.Objects.Locations.Repositories;
using SmartLib;
using System.ComponentModel;

namespace GrpcWinForms.Objects.Locations.Views
{
    /// <summary>
    /// Склады и места хранения.
    /// Слева — дерево страна → город → склады (склад добавляется в текущий город),
    /// справа — места хранения текущего склада (комната → стеллаж → полка);
    /// верхняя строка справа — сам склад. У склада и места — краткое обозначение (КО),
    /// полное обозначение места — от склада: A-C-1.
    /// </summary>
    public partial class WarehousesForm : Form
    {
        private int warehousesRequest;   // номер последнего запроса: ответы на старые отбрасываются
        private int placesRequest;
        private int selectWarehouseId;   // склад, который выбрать после перестроения дерева
        private int selectPlaceId;       // место, которое выбрать после перестроения дерева
        private Location? currentWarehouse;

        protected override string? RightCode => GlobalRights.Warehouses;

        /// <summary>«Редактировать» остаётся: без права карточка открывается для просмотра.</summary>
        protected override void ApplyRights(bool canEdit)
        {
            btnWhNew.Enabled = canEdit;
            btnWhDelete.Enabled = canEdit;
            btnWhMerge.Enabled = canEdit;
            SetPlacesEnabled(currentWarehouse != null);
        }

        public WarehousesForm()
        {
            InitializeComponent();
            if (LicenseManager.UsageMode == LicenseUsageMode.Designtime) return;

            btnWhNew.Click += async (s, e) => await NewWarehouseAsync();
            btnWhEdit.Click += async (s, e) => await EditWarehouseAsync();
            btnWhDelete.Click += async (s, e) => await DeleteWarehouseAsync();
            btnWhRefresh.Click += async (s, e) => await LoadWarehousesAsync();
            btnPlNew.Click += async (s, e) => await NewPlaceAsync();
            btnPlEdit.Click += async (s, e) => await EditPlaceAsync();
            btnPlDelete.Click += async (s, e) => await DeletePlaceAsync();
            btnPlRefresh.Click += async (s, e) => await LoadPlacesAsync();
            btnWhMerge.Click += async (s, e) => await MergeWarehousesAsync();
            btnPlMove.Click += async (s, e) => await MovePlacesAsync();
            btnPlMerge.Click += async (s, e) => await MergePlacesAsync();

            gridWarehouses.AfterRowColChange += async (s, e) =>
            {
                if (e.OldRange.r1 != e.NewRange.r1) await LoadPlacesAsync();
            };
            gridWarehouses.DoubleClick += async (s, e) =>
            {
                if (IsDataRowUnderMouse(gridWarehouses) && CurrentWarehouseRow()?.Type == LocationType.LocationWarehouse)
                    await EditWarehouseAsync();
            };
            gridPlaces.DoubleClick += async (s, e) =>
            {
                if (IsDataRowUnderMouse(gridPlaces) && (CurrentPlaceRow()?.Id ?? 0) > 0)
                    await EditPlaceAsync();
            };

            txtSearch.KeyDown += async (s, e) =>
            {
                if (e.KeyCode != Keys.Enter) return;
                e.SuppressKeyPress = true;
                await LoadWarehousesAsync();
            };
            txtPlSearch.KeyDown += async (s, e) =>
            {
                if (e.KeyCode != Keys.Enter) return;
                e.SuppressKeyPress = true;
                await LoadPlacesAsync();
            };

            Load += async (s, e) => await LoadWarehousesAsync();
        }

        #region Склады (левая часть)

        /// <summary>Дерево страна → город → склады; отбор по наименованию склада.</summary>
        private async Task LoadWarehousesAsync()
        {
            int request = ++warehousesRequest;
            if (selectWarehouseId == 0) selectWarehouseId = CurrentWarehouseRow()?.Id ?? 0;

            Utils.SetBusy(true, gridWarehouses);
            try
            {
                List<Location> locations = await LocationsRepository.ListAsync(
                    LocationType.LocationWarehouse, txtSearch.Text.Trim());
                if (request != warehousesRequest) return;

                gridWarehouses.BeginUpdate();
                try
                {
                    gridWarehouses.BuildTree(WarehouseTreeItem.FromLocations(locations));
                    FillLevels(gridWarehouses, btnWhLevels);
                    gridWarehouses.ExpandByLevel(gridWarehouses.GetDepth());
                }
                finally
                {
                    gridWarehouses.EndUpdate();
                }

                if (!SelectRow(gridWarehouses, selectWarehouseId))
                    SelectRow(gridWarehouses, locations.FirstOrDefault(l => l.Type == LocationType.LocationWarehouse)?.Id ?? 0);
            }
            catch (Exception ex)
            {
                if (request == warehousesRequest)
                    ShowError("Ошибка при получении складов", ex);
            }
            finally
            {
                if (request == warehousesRequest)
                {
                    selectWarehouseId = 0;
                    Utils.SetBusy(false, gridWarehouses);
                }
            }

            if (request == warehousesRequest) await LoadPlacesAsync();
        }

        private WarehouseTreeItem? CurrentWarehouseRow() => gridWarehouses.GetModelRow<WarehouseTreeItem>(gridWarehouses.Row);

        /// <summary>Новый склад в текущем городе (если текущая строка — склад, то в его городе).</summary>
        private async Task NewWarehouseAsync()
        {
            WarehouseTreeItem? row = CurrentWarehouseRow();
            Location? city = row?.Type switch
            {
                LocationType.LocationCity => row.Location,
                LocationType.LocationWarehouse => ParentLocation(gridWarehouses, row.Location!.ParentId),
                _ => null
            };
            if (city == null)
            {
                MessageBox.Show(this, "Встаньте на город или район, в который нужно добавить склад.", Text,
                    MessageBoxButtons.OK, MessageBoxIcon.Information);
                return;
            }

            using var form = new WarehouseItemForm { Text = "Новый склад", ParentText = city.Names };
            if (form.ShowDialog(this) != DialogResult.OK) return;

            await SaveAsync(gridWarehouses, async () =>
            {
                Location created = await LocationsRepository.CreateAsync(new Location
                {
                    ParentId = city.Id,
                    Type = LocationType.LocationWarehouse,
                    Name = form.ItemName,
                    Code = form.ItemCode
                });
                selectWarehouseId = created.Id;
            });
            await LoadWarehousesAsync();
        }

        private async Task EditWarehouseAsync()
        {
            WarehouseTreeItem? row = CurrentWarehouseRow();
            if (row?.Type != LocationType.LocationWarehouse)
            {
                MessageBox.Show(this, "Выберите склад.", Text, MessageBoxButtons.OK, MessageBoxIcon.Information);
                return;
            }
            Location warehouse = row.Location!;
            string city = ParentLocation(gridWarehouses, warehouse.ParentId)?.Names ?? string.Empty;

            using var form = new WarehouseItemForm
            {
                Text = "Склад",
                ParentText = city,
                ItemName = warehouse.Name,
                ItemCode = warehouse.Code,
                ViewOnly = !CanEdit
            };
            if (form.ShowDialog(this) != DialogResult.OK) return;
            if (form.ItemName == warehouse.Name && form.ItemCode == warehouse.Code) return;

            bool saved = await SaveAsync(gridWarehouses, async () =>
                await LocationsRepository.SaveAsync(new Location { Id = warehouse.Id, Name = form.ItemName, Code = form.ItemCode }));
            if (!saved) return;

            selectWarehouseId = warehouse.Id;
            await LoadWarehousesAsync();        // КО склада входит в обозначения всех его мест — места перечитываются тоже
        }

        private async Task DeleteWarehouseAsync()
        {
            WarehouseTreeItem? row = CurrentWarehouseRow();
            if (row?.Type != LocationType.LocationWarehouse)
            {
                MessageBox.Show(this, "Выберите склад.", Text, MessageBoxButtons.OK, MessageBoxIcon.Information);
                return;
            }
            if (MessageBox.Show(this, $"Удалить склад «{row.Name}»?", Text,
                    MessageBoxButtons.YesNo, MessageBoxIcon.Question) != DialogResult.Yes) return;

            List<int> undeleted = new();
            bool done = await SaveAsync(gridWarehouses, async () =>
                undeleted = await LocationsRepository.DeleteAsync(new[] { row.Id }));
            if (!done) return;

            if (undeleted.Count > 0)
                MessageBox.Show(this, "Склад не удалён: в нём есть места хранения или на него ссылаются документы, остатки и т.д.",
                    Text, MessageBoxButtons.OK, MessageBoxIcon.Warning);
            else
                selectWarehouseId = row.Location!.ParentId;   // встать на город удалённого склада
            await LoadWarehousesAsync();
        }

        #endregion

        #region Места хранения (правая часть)

        /// <summary>
        /// Места текущего склада (с отбором по наименованию — найденные места и их предки).
        /// Верхняя строка — сам склад.
        /// </summary>
        private async Task LoadPlacesAsync()
        {
            int request = ++placesRequest;
            WarehouseTreeItem? row = CurrentWarehouseRow();
            currentWarehouse = row?.Type == LocationType.LocationWarehouse ? row.Location : null;
            SetPlacesEnabled(currentWarehouse != null);

            if (currentWarehouse == null)
            {
                gridPlaces.Rows.Count = gridPlaces.Rows.Fixed + gridPlaces.Footers.Descriptions.Count;
                btnPlLevels.DropDownItems.Clear();
                return;
            }
            if (selectPlaceId == 0) selectPlaceId = CurrentPlaceRow()?.Id ?? 0;

            Location warehouse = currentWarehouse;
            Utils.SetBusy(true, gridPlaces);
            try
            {
                List<Location> places = await LocationsRepository.ListAsync(
                    LocationType.LocationStorage, txtPlSearch.Text.Trim(), warehouse.Id);
                if (request != placesRequest) return;

                // Склад придёт в списке как предок мест; его строку заменяет корень дерева
                places.RemoveAll(p => p.Id == warehouse.Id);

                gridPlaces.BeginUpdate();
                try
                {
                    gridPlaces.BuildTree(WarehouseTreeItem.FromLocations(places));
                    // Корень дерева — склад
                    int root = gridPlaces.Rows.Fixed;
                    if (root < gridPlaces.Rows.Count)
                    {
                        gridPlaces[root, "Name"] = warehouse.Name;
                        gridPlaces[root, "TypeName"] = WarehouseTreeItem.TypeText(LocationType.LocationWarehouse);
                        gridPlaces[root, "Code"] = warehouse.Code;
                        gridPlaces[root, "Codes"] = warehouse.Code;
                    }
                    FillLevels(gridPlaces, btnPlLevels);
                    gridPlaces.ExpandByLevel(gridPlaces.GetDepth());
                }
                finally
                {
                    gridPlaces.EndUpdate();
                }

                if (!SelectRow(gridPlaces, selectPlaceId) && gridPlaces.Rows.Count > gridPlaces.Rows.Fixed)
                    gridPlaces.Row = gridPlaces.Rows.Fixed;
            }
            catch (Exception ex)
            {
                if (request == placesRequest)
                    ShowError("Ошибка при получении мест хранения", ex);
            }
            finally
            {
                if (request == placesRequest)
                {
                    selectPlaceId = 0;
                    Utils.SetBusy(false, gridPlaces);
                }
            }
        }

        /// <summary>Строка мест; у корня (склада) Id = 0.</summary>
        private WarehouseTreeItem? CurrentPlaceRow() => gridPlaces.GetModelRow<WarehouseTreeItem>(gridPlaces.Row);

        private void SetPlacesEnabled(bool enabled)
        {
            foreach (ToolStripItem item in tsPlaces.Items) item.Enabled = enabled;
            if (CanEdit) return;
            btnPlNew.Enabled = btnPlDelete.Enabled = btnPlMove.Enabled = btnPlMerge.Enabled = false;
        }

        /// <summary>Новое место в текущую строку: в склад (верхняя строка) или в выбранное место.</summary>
        private async Task NewPlaceAsync()
        {
            if (currentWarehouse == null) return;
            Location warehouse = currentWarehouse;
            Location? parentPlace = CurrentPlaceRow()?.Location;          // null — корень, т.е. склад
            int parentId = parentPlace?.Id ?? warehouse.Id;
            string parentText = parentPlace == null
                ? $"{warehouse.Code}  {warehouse.Name}"
                : $"{parentPlace.Codes}  {parentPlace.Name}";

            using var form = new WarehouseItemForm { Text = "Новое место хранения", ParentText = parentText };
            if (form.ShowDialog(this) != DialogResult.OK) return;

            await SaveAsync(gridPlaces, async () =>
            {
                Location created = await LocationsRepository.CreateAsync(new Location
                {
                    ParentId = parentId,
                    Type = LocationType.LocationStorage,
                    Name = form.ItemName,
                    Code = form.ItemCode
                });
                selectPlaceId = created.Id;
            });
            await LoadPlacesAsync();
        }

        private async Task EditPlaceAsync()
        {
            WarehouseTreeItem? row = CurrentPlaceRow();
            if (row?.Location == null)
            {
                if (currentWarehouse != null) await EditWarehouseAsync();   // верхняя строка — склад
                return;
            }
            Location place = row.Location;
            Location? parent = ParentLocation(gridPlaces, place.ParentId);
            string parentText = parent == null
                ? $"{currentWarehouse?.Code}  {currentWarehouse?.Name}"
                : $"{parent.Codes}  {parent.Name}";

            using var form = new WarehouseItemForm
            {
                Text = "Место хранения",
                ParentText = parentText,
                ItemName = place.Name,
                ItemCode = place.Code,
                ViewOnly = !CanEdit
            };
            if (form.ShowDialog(this) != DialogResult.OK) return;
            if (form.ItemName == place.Name && form.ItemCode == place.Code) return;

            bool saved = await SaveAsync(gridPlaces, async () =>
                await LocationsRepository.SaveAsync(new Location { Id = place.Id, Name = form.ItemName, Code = form.ItemCode }));
            if (!saved) return;

            selectPlaceId = place.Id;
            await LoadPlacesAsync();          // КО места входит в обозначения вложенных мест
        }

        /// <summary>Удаление места вместе с вложенными. Места, на которые есть ссылки, остаются.</summary>
        private async Task DeletePlaceAsync()
        {
            WarehouseTreeItem? row = CurrentPlaceRow();
            if (row?.Location == null)
            {
                MessageBox.Show(this, "Выберите место хранения.", Text, MessageBoxButtons.OK, MessageBoxIcon.Information);
                return;
            }

            List<int> ids = SubtreeIds(gridPlaces.Rows[gridPlaces.Row].Node);
            string question = ids.Count > 1
                ? $"Удалить место «{row.Name}» и вложенные в него места ({ids.Count - 1})?"
                : $"Удалить место «{row.Name}»?";
            if (MessageBox.Show(this, question, Text, MessageBoxButtons.YesNo, MessageBoxIcon.Question) != DialogResult.Yes) return;

            List<int> undeleted = new();
            bool done = await SaveAsync(gridPlaces, async () => undeleted = await LocationsRepository.DeleteAsync(ids));
            if (!done) return;

            if (undeleted.Count > 0)
                MessageBox.Show(this, $"Не удалено мест: {undeleted.Count} — на них ссылаются документы, остатки и т.д.",
                    Text, MessageBoxButtons.OK, MessageBoxIcon.Warning);
            else
                selectPlaceId = row.Location.ParentId;      // встать на родителя удалённого места
            await LoadPlacesAsync();
        }

        /// <summary>Id мест узла и всех вложенных (вложенные — раньше, но порядок удаления определяет сервер).</summary>
        private static List<int> SubtreeIds(Node node)
        {
            var ids = new List<int>();
            var stack = new Stack<Node>();
            stack.Push(node);
            while (stack.Count > 0)
            {
                Node current = stack.Pop();
                if (current.Key is WarehouseTreeItem item && item.Id > 0) ids.Add(item.Id);
                foreach (Node child in current.Nodes) stack.Push(child);
            }
            return ids;
        }

        #endregion

        #region Объединение и перенос

        /// <summary>
        /// Объединение помеченных складов: основной выбирается в списке, места хранения,
        /// документы и остатки остальных переходят к нему, остальные удаляются. Необратимо.
        /// </summary>
        private async Task MergeWarehousesAsync()
        {
            List<WarehouseTreeItem> marked = MarkedItems(gridWarehouses, false);
            if (marked.Any(i => i.Type != LocationType.LocationWarehouse))
            {
                MessageBox.Show(this, "Объединять можно только склады — снимите пометки со стран и городов.", Text,
                    MessageBoxButtons.OK, MessageBoxIcon.Information);
                return;
            }
            if (marked.Count < 2)
            {
                MessageBox.Show(this, "Пометьте два склада или больше.", Text, MessageBoxButtons.OK, MessageBoxIcon.Information);
                return;
            }

            int mainId = ChooseMain(marked, "Объединение складов",
                "Выберите основной склад. Остальные склады будут объединены с ним и удалены.",
                CurrentWarehouseRow()?.Id ?? 0);
            if (mainId == 0) return;
            WarehouseTreeItem main = marked.First(i => i.Id == mainId);
            List<WarehouseTreeItem> others = marked.Where(i => i.Id != mainId).ToList();

            if (MessageBox.Show(this,
                    $"Объединить {Names(others)} со складом «{main.Name}»?" + Environment.NewLine + Environment.NewLine +
                    $"Места хранения, документы и остатки перейдут в «{main.Name}», объединяемые склады будут удалены. " +
                    "Отменить объединение нельзя.",
                    Text, MessageBoxButtons.YesNo, MessageBoxIcon.Warning, MessageBoxDefaultButton.Button2) != DialogResult.Yes) return;

            bool done = await SaveAsync(gridWarehouses, async () =>
                await LocationsRepository.MergeAsync(main.Id, others.Select(i => i.Id)));
            if (!done) return;

            gridWarehouses.SelectedRows?.Clear();               // индексы строк после перестроения дерева другие
            selectWarehouseId = main.Id;
            await LoadWarehousesAsync();
        }

        /// <summary>Объединение помеченных мест текущего склада (как складов). Необратимо.</summary>
        private async Task MergePlacesAsync()
        {
            if (currentWarehouse == null) return;
            List<WarehouseTreeItem> marked = MarkedItems(gridPlaces, false);
            if (marked.Count < 2)
            {
                MessageBox.Show(this, "Пометьте два места хранения или больше.", Text, MessageBoxButtons.OK, MessageBoxIcon.Information);
                return;
            }

            int mainId = ChooseMain(marked, "Объединение мест хранения",
                "Выберите основное место. Остальные места будут объединены с ним и удалены.",
                CurrentPlaceRow()?.Id ?? 0);
            if (mainId == 0) return;
            WarehouseTreeItem main = marked.First(i => i.Id == mainId);
            List<WarehouseTreeItem> others = marked.Where(i => i.Id != mainId).ToList();

            if (MessageBox.Show(this,
                    $"Объединить {Names(others)} с местом «{main.Name}»?" + Environment.NewLine + Environment.NewLine +
                    $"Вложенные места, строки документов и остатки перейдут в «{main.Name}», объединяемые места будут удалены. " +
                    "Отменить объединение нельзя.",
                    Text, MessageBoxButtons.YesNo, MessageBoxIcon.Warning, MessageBoxDefaultButton.Button2) != DialogResult.Yes) return;

            bool done = await SaveAsync(gridPlaces, async () =>
                await LocationsRepository.MergeAsync(main.Id, others.Select(i => i.Id)));
            if (!done) return;

            gridPlaces.SelectedRows?.Clear();
            selectPlaceId = main.Id;
            await LoadPlacesAsync();
        }

        /// <summary>
        /// Перенос помеченных мест (если пометок нет — текущего) в другое место этого же склада
        /// или в сам склад. Помеченное место внутри другого помеченного переезжает вместе с ним.
        /// </summary>
        private async Task MovePlacesAsync()
        {
            if (currentWarehouse == null) return;
            Location warehouse = currentWarehouse;
            List<WarehouseTreeItem> marked = MarkedItems(gridPlaces, true);
            if (marked.Count == 0)
            {
                MessageBox.Show(this, "Выберите место хранения, которое нужно перенести.", Text,
                    MessageBoxButtons.OK, MessageBoxIcon.Information);
                return;
            }

            var markedIds = marked.Select(i => i.Id).ToHashSet();
            List<WarehouseTreeItem> moving = marked
                .Where(i => !PathIds(i.Location!).Any(id => id != i.Id && markedIds.Contains(id)))
                .ToList();
            var movingIds = moving.Select(i => i.Id).ToHashSet();

            // Куда: склад и места, кроме переносимых и вложенных в них
            var targets = new List<(int Id, string Text)> { (warehouse.Id, $"{warehouse.Code}  {warehouse.Name} (склад)") };
            for (int r = gridPlaces.Rows.Fixed; r < gridPlaces.Rows.Count; r++)
            {
                Location? place = gridPlaces.GetModelRow<WarehouseTreeItem>(r)?.Location;
                if (place == null || PathIds(place).Any(movingIds.Contains)) continue;
                targets.Add((place.Id, $"{place.Codes}  {place.Name}"));
            }

            int targetId;
            using (var form = new ChoiceForm
            {
                Text = "Перенос мест хранения",
                Prompt = moving.Count == 1 ? $"Куда перенести «{moving[0].Name}»?" : $"Куда перенести {Names(moving)}?"
            })
            {
                form.SetItems(targets);
                if (form.ShowDialog(this) != DialogResult.OK) return;
                targetId = form.SelectedId;
            }
            moving.RemoveAll(i => i.Location!.ParentId == targetId);   // уже там
            if (moving.Count == 0) return;

            // Каждое место переносится отдельно: ошибка одного не мешает остальным
            var errors = new List<string>();
            Utils.SetBusy(true, this);
            try
            {
                foreach (WarehouseTreeItem item in moving)
                {
                    try
                    {
                        await LocationsRepository.SaveAsync(new Location { Id = item.Id, ParentId = targetId });
                    }
                    catch (Exception ex)
                    {
                        errors.Add($"«{item.Name}»: {ex.Message}");
                    }
                }
            }
            finally
            {
                Utils.SetBusy(false, this);
            }

            gridPlaces.SelectedRows?.Clear();
            selectPlaceId = moving[0].Id;
            await LoadPlacesAsync();

            if (errors.Count > 0)
                MessageBox.Show(this, (errors.Count == moving.Count ? "Не перенесено:" : "Перенесены не все:")
                    + Environment.NewLine + string.Join(Environment.NewLine, errors),
                    Text, MessageBoxButtons.OK, MessageBoxIcon.Warning);
        }

        /// <summary>Выбор основной записи из помеченных; 0 — отказ.</summary>
        private int ChooseMain(List<WarehouseTreeItem> items, string title, string prompt, int defaultId)
        {
            using var form = new ChoiceForm { Text = title, Prompt = prompt };
            form.SetItems(items.Select(i => (i.Id, $"{(string.IsNullOrEmpty(i.Codes) ? i.Code : i.Codes)}  {i.Name}")), defaultId);
            return form.ShowDialog(this) == DialogResult.OK ? form.SelectedId : 0;
        }

        /// <summary>Помеченные строки (без корня); если пометок нет и allowCurrent — текущая строка.</summary>
        private static List<WarehouseTreeItem> MarkedItems(SmartGrid grid, bool allowCurrent)
        {
            var rows = new SortedSet<int>();
            if (grid.SelectedRows != null)
                foreach (int r in grid.SelectedRows) rows.Add(r);
            if (rows.Count == 0 && allowCurrent && grid.Row >= grid.Rows.Fixed) rows.Add(grid.Row);

            return rows
                .Where(r => r >= grid.Rows.Fixed && r < grid.Rows.Count)
                .Select(r => grid.GetModelRow<WarehouseTreeItem>(r))
                .Where(i => i?.Location != null)
                .Select(i => i!)
                .ToList();
        }

        /// <summary>Id на пути записи от корня (location_ids), включая её саму.</summary>
        private static IEnumerable<int> PathIds(Location location) =>
            (location.Ids ?? string.Empty).Split(',', StringSplitOptions.RemoveEmptyEntries)
                .Select(part => int.TryParse(part.Trim(), out int id) ? id : 0)
                .Where(id => id > 0);

        /// <summary>«Склад 2», «Склад 3» и ещё N — для вопросов.</summary>
        private static string Names(List<WarehouseTreeItem> items)
        {
            string names = string.Join(", ", items.Take(5).Select(i => $"«{i.Name}»"));
            return items.Count > 5 ? $"{names} и ещё {items.Count - 5}" : names;
        }

        #endregion

        #region Общие методы

        /// <summary>Запись по Id среди строк дерева (родитель текущей записи); null — нет в дереве.</summary>
        private static Location? ParentLocation(SmartGrid grid, int id)
        {
            if (id <= 0) return null;
            for (int r = grid.Rows.Fixed; r < grid.Rows.Count; r++)
            {
                WarehouseTreeItem? item = grid.GetModelRow<WarehouseTreeItem>(r);
                if (item?.Id == id) return item.Location;
            }
            return null;
        }

        /// <summary>Делает текущей строку с Id (раскрывая её предков); false — такой строки нет.</summary>
        private static bool SelectRow(SmartGrid grid, int id)
        {
            if (id <= 0) return false;
            for (int r = grid.Rows.Fixed; r < grid.Rows.Count; r++)
            {
                if (grid.GetModelRow<WarehouseTreeItem>(r)?.Id != id) continue;
                grid.Rows[r].Node?.EnsureVisible();
                grid.Row = r;
                grid.ShowCell(r, Math.Max(grid.Col, grid.Cols.Fixed));
                return true;
            }
            return false;
        }

        private static bool IsDataRowUnderMouse(SmartGrid grid) => grid.ItemAt<object>(grid.MouseRow) != null;

        /// <summary>Пункты «Уровень 1..N» по глубине дерева.</summary>
        private static void FillLevels(SmartGrid grid, ToolStripSplitButton button)
        {
            button.DropDownItems.Clear();
            int depth = grid.GetDepth();
            for (int i = 1; i <= depth; i++)
            {
                int level = i;
                var item = new ToolStripMenuItem($"Уровень {level}");
                item.Click += (s, e) =>
                {
                    grid.BeginUpdate();
                    grid.ExpandByLevel(level);
                    grid.EndUpdate();
                };
                button.DropDownItems.Add(item);
            }
        }

        /// <summary>Вызов сервера с курсором ожидания; ошибка показывается. true — успешно.</summary>
        private async Task<bool> SaveAsync(SmartGrid grid, Func<Task> action)
        {
            Utils.SetBusy(true, this);
            try
            {
                await action();
                return true;
            }
            catch (Exception ex)
            {
                Utils.SetBusy(false, this);
                ShowError("Не удалось сохранить", ex);
                return false;
            }
            finally
            {
                Utils.SetBusy(false, this);
            }
        }

        private void ShowError(string caption, Exception ex) =>
            MessageBox.Show(this, ex.Message, caption, MessageBoxButtons.OK, MessageBoxIcon.Error);

        #endregion
    }
}
