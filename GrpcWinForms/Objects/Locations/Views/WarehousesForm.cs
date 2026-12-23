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
                ItemCode = warehouse.Code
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

                // gridPlaces.BeginUpdate();
                try
                {
                    gridPlaces.BuildTree(WarehouseTreeItem.FromLocations(places));
                    // Корень дерева — склад
                    int root = gridPlaces.Rows.Fixed;
                    if (root < gridPlaces.Rows.Count)
                    {
                        gridPlaces[root, "Name"] = warehouse.Name;
                        gridPlaces[root, "Code"] = warehouse.Code;
                        gridPlaces[root, "Codes"] = warehouse.Code;
                    }
                    FillLevels(gridPlaces, btnPlLevels);
                    gridPlaces.ExpandByLevel(gridPlaces.GetDepth());
                }
                finally
                {
                    // gridPlaces.EndUpdate();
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
                ItemCode = place.Code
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

        private static bool IsDataRowUnderMouse(SmartGrid grid)
        {
            HitTestInfo hit = grid.HitTest(grid.PointToClient(Control.MousePosition));
            return hit.Row >= grid.Rows.Fixed;
        }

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
