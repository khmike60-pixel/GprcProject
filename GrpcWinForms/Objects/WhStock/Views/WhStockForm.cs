using C1.DataCollection;
using C1.DataCollection.BindingList;
using C1.Win.FlexGrid;
using GrpcWinForms.Controls.TreeBox;
using GrpcWinForms.Models;
using GrpcWinForms.Objects.Products.ProductsForm;
using GrpcWinForms.Objects.WhDocuments.Models;
using GrpcWinForms.Objects.WhStock.Models;
using GrpcWinForms.Objects.WhStock.Repositories;
using System.ComponentModel;

namespace GrpcWinForms.Objects.WhStock.Views
{
    /// <summary>
    /// Остатки товаров — по образцу каталога («Номенклатура»): слева дерево каталога, справа товары
    /// текущего узла и вложенных с наличием, бронью и свободным количеством.
    /// Отбор: дата (на конец дня; сегодня — на текущий момент), склад или место хранения, наименование, «Только с остатком» (в дереве остаются узлы
    /// с найденными товарами). Обновляется сама, когда ордер изменил остатки (WhStockEventService). Остатки читаются одним запросом; переход по дереву сервер не вызывает.
    /// </summary>
    public partial class WhStockForm : Form
    {
        private const string Caption = "Остатки";

        private List<WhStockRow> rows = new();                       // остатки по текущему отбору, весь каталог
        private readonly Dictionary<int, int> parents = new();       // узел каталога → родитель
        private bool placesReady;                                    // дерево складов построено
        private string appliedName = string.Empty;                   // наименование, по которому сделан отбор
        private int placeId;                                         // выбранный склад или место; 0 — все
        private DateTime stockDate = DateTime.Today;                 // дата, на которую показаны остатки
        private bool dateIsToday = true;                             // выбрано «сегодня»: после полуночи дата сдвигается сама
        private int stockRequest;                                    // номер последнего запроса: старые ответы отбрасываются
        private bool treeUpdating;                                   // дерево перестраивается: список обновим один раз в конце

        public WhStockForm()
        {
            InitializeComponent();
            if (LicenseManager.UsageMode == LicenseUsageMode.Designtime) return;

            smartGrid1.AfterRowColChange += (s, e) =>
            {
                if (!treeUpdating && e.OldRange.r1 != e.NewRange.r1) ShowProducts();
            };
            txtName.KeyDown += async (s, e) =>
            {
                if (e.KeyCode != Keys.Enter) return;
                e.SuppressKeyPress = true;
                await LoadStockAsync();
            };
            tbDate.Value = stockDate;
            // Дата из календаря — сразу, набранная вручную — по Enter или при выходе из поля.
            // BeginInvoke: Value обновляется после события текста
            tbDate.TextChanged += (s, e) => { if (IsHandleCreated) BeginInvoke(new Action(ApplyDate)); };
            tbDate.Leave += (s, e) => { if (IsHandleCreated) BeginInvoke(new Action(ApplyDate)); };
            tbDate.KeyDown += (s, e) =>
            {
                if (e.KeyCode != Keys.Enter) return;
                e.SuppressKeyPress = true;
                tbPlace.Focus();                 // выход из поля: дата принимается
            };
            checkOnlyPresent.CheckedChanged += async (s, e) => await LoadStockAsync();
            tbPlace.TreeView.SelectionChanged += async (s, e) =>
            {
                if (!placesReady) return;
                int id = SelectedPlaceId();
                if (id == placeId) return;
                placeId = id;
                await LoadStockAsync();
            };
        }

        private async void WhStockForm_Load(object sender, EventArgs e)
        {
            WhStockEventService.Instance.WhStockChanged += OnWhStockChanged;
            FormClosed += (s, a) => WhStockEventService.Instance.WhStockChanged -= OnWhStockChanged;

            await LoadPlacesAsync();
            await LoadCatalogAsync();
        }

        #region Загрузка

        /// <summary>Ордер изменил остатки: перечитываем их с прежним отбором, узел и товар остаются текущими.</summary>
        private async void OnWhStockChanged(object? sender, WhStockChangedEventArgs e)
        {
            if (IsDisposed || parents.Count == 0) return;      // каталог ещё загружается: остатки прочитаются следом
            await LoadStockAsync(keepName: true);
        }

        private async Task LoadPlacesAsync()
        {
            try
            {
                List<TreePlace> places = await WhStockRepository.ListPlacesAsync();
                if (IsDisposed) return;
                tbPlace.BuildTree(places);           // корень «...» — все склады
                placeId = SelectedPlaceId();
                placesReady = true;
            }
            catch (Exception ex)
            {
                ShowError("Ошибка при получении складов: ", ex);
            }
        }

        /// <summary>Каталог и остатки.</summary>
        private async Task LoadCatalogAsync()
        {
            Utils.SetBusy(true, this);
            try
            {
                List<TreeCatalog> catalog = await WhStockRepository.ListCatalogAsync();
                if (IsDisposed) return;

                parents.Clear();
                foreach (TreeCatalog node in catalog) parents[node.Id] = node.ParentId;

                int current = CatalogId(smartGrid1.Row);
                treeUpdating = true;
                smartGrid1.BeginUpdate();
                try
                {
                    smartGrid1.BuildTree(new BindingList<TreeCatalog>(catalog));
                    BuildLevels();
                    int row = current > 0 ? FindCatalogRow(current) : -1;
                    if (row >= 0) smartGrid1.Row = row;
                }
                finally
                {
                    smartGrid1.EndUpdate();
                    treeUpdating = false;
                }
            }
            catch (Exception ex)
            {
                ShowError("Ошибка при получении каталога: ", ex);
                return;
            }
            finally
            {
                if (!IsDisposed) Utils.SetBusy(false, this);
            }

            await LoadStockAsync();
        }

        /// <summary>
        /// Остатки по отбору; затем обновляются видимость узлов дерева и список товаров.
        /// keepName — оставить прежний отбор по наименованию (в поле может быть недописанная строка).
        /// </summary>
        private async Task LoadStockAsync(bool keepName = false)
        {
            if (!keepName) appliedName = txtName.Text?.Trim() ?? string.Empty;
            if (dateIsToday && stockDate != DateTime.Today)        // форма открыта со вчерашнего дня
            {
                stockDate = DateTime.Today;
                tbDate.Value = stockDate;
            }

            int request = ++stockRequest;
            Utils.SetBusy(true, this);
            try
            {
                List<WhStockRow> loaded = await WhStockRepository.ListAsync(
                    stockDate, placeId, appliedName, checkOnlyPresent.Checked);
                if (request != stockRequest || IsDisposed) return;       // уже запущен другой запрос

                rows = loaded;
                UpdateTree();
                ShowProducts();
            }
            catch (Exception ex)
            {
                if (request == stockRequest) ShowError("Ошибка при получении остатков: ", ex);
            }
            finally
            {
                if (request == stockRequest && !IsDisposed) Utils.SetBusy(false, this);
            }
        }

        private void ShowError(string text, Exception ex)
        {
            if (IsDisposed) return;
            Utils.SetBusy(false, this);
            MessageBox.Show(this, text + ex.Message, Caption, MessageBoxButtons.OK, MessageBoxIcon.Error);
        }

        /// <summary>Применяет дату из поля, если она изменилась. Пустая и будущая дата — сегодня.</summary>
        private async void ApplyDate()
        {
            if (IsDisposed) return;
            DateTime date = tbDate.Value is DateTime d ? d.Date : DateTime.Today;
            if (date > DateTime.Today) date = DateTime.Today;
            if (date == stockDate) return;

            stockDate = date;
            dateIsToday = date == DateTime.Today;
            if (!(tbDate.Value is DateTime shown && shown.Date == date)) tbDate.Value = date;
            await LoadStockAsync();
        }

        /// <summary>Выбранный склад или место; 0 — «...» или ничего не выбрано.</summary>
        private int SelectedPlaceId()
        {
            ITreeBoxData? place = tbPlace.SelectedNode;
            return place != null && place.Id > 0 ? place.Id : 0;
        }

        #endregion

        #region Дерево каталога

        /// <summary>Id узла каталога в строке; 0 — корень «...» (у него нет модели каталога).</summary>
        private int CatalogId(int row)
        {
            if (row < smartGrid1.Rows.Fixed || row >= smartGrid1.Rows.Count) return 0;
            int id = smartGrid1.GetModelRow<TreeCatalog>(row)?.Id ?? 0;
            return id > 0 ? id : 0;
        }

        private int FindCatalogRow(int id)
        {
            for (int r = smartGrid1.Rows.Fixed; r < smartGrid1.Rows.Count; r++)
                if (CatalogId(r) == id) return r;
            return -1;
        }

        /// <summary>Узел и его предки до корня каталога.</summary>
        private IEnumerable<int> PathOf(int id)
        {
            for (int depth = 0; id > 0 && depth < 50; depth++)           // 50 — защита от цикла в данных
            {
                yield return id;
                if (!parents.TryGetValue(id, out id)) yield break;
            }
        }

        /// <summary>
        /// Видимость узлов: при отборе — только узлы с найденными товарами, при «Только текущая ветка» —
        /// только ветка текущего узла. Корень «...» виден всегда; если текущая строка скрыта, текущим становится он.
        /// </summary>
        private void UpdateTree()
        {
            HashSet<int>? found = null;
            if (checkOnlyPresent.Checked || appliedName.Length > 0)
            {
                found = new HashSet<int>();
                foreach (int node in rows.Select(r => r.ParentId).Distinct()) found.UnionWith(PathOf(node));
            }

            int current = CatalogId(smartGrid1.Row);
            HashSet<int>? branch = toolStripButtonPath.Checked && current > 0 ? PathOf(current).ToHashSet() : null;

            treeUpdating = true;
            smartGrid1.BeginUpdate();
            try
            {
                for (int r = smartGrid1.Rows.Fixed; r < smartGrid1.Rows.Count; r++)
                {
                    int id = CatalogId(r);
                    smartGrid1.Rows[r].Visible = id == 0
                        || ((found == null || found.Contains(id))
                            && (branch == null || branch.Contains(id) || PathOf(id).Contains(current)));
                }

                if (smartGrid1.Row >= smartGrid1.Rows.Fixed && !smartGrid1.Rows[smartGrid1.Row].Visible)
                    smartGrid1.Row = smartGrid1.Rows.Fixed;
            }
            finally
            {
                smartGrid1.EndUpdate();
                treeUpdating = false;
            }
        }

        /// <summary>Меню «Уровень группировок» по глубине дерева.</summary>
        private void BuildLevels()
        {
            toolStripButtonLevels.DropDownItems.Clear();
            int depth = smartGrid1.GetDepth();
            for (int i = 1; i <= depth; i++)
            {
                int level = i;                       // своя копия для обработчика
                var item = new ToolStripMenuItem($"Уровень {level}");
                item.Click += (s, e) => ExpandTo(level);
                toolStripButtonLevels.DropDownItems.Add(item);
            }
        }

        private void ExpandTo(int level)
        {
            smartGrid1.BeginUpdate();
            smartGrid1.ExpandByLevel(level);
            smartGrid1.EndUpdate();
        }

        private void toolStripButtonLevels_ButtonClick(object sender, EventArgs e) => ExpandTo(1);

        private void toolStripButtonPath_Click(object sender, EventArgs e)
        {
            UpdateTree();
            ShowProducts();
        }

        private async void toolStripButtonRefresh_Click(object sender, EventArgs e) => await LoadCatalogAsync();

        #endregion

        #region Товары

        /// <summary>Товары текущего узла и вложенных; у корня «...» — все. Текущий товар сохраняется.</summary>
        private void ShowProducts()
        {
            int nodeId = CatalogId(smartGrid1.Row);
            int productId = gridProducts.GetModelRow<WhStockRow>(gridProducts.Row)?.Id ?? 0;

            List<WhStockRow> shown = rows;
            if (nodeId > 0)
            {
                HashSet<int> nodes = parents.Keys.Where(id => PathOf(id).Contains(nodeId)).ToHashSet();
                shown = rows.Where(r => nodes.Contains(r.ParentId)).ToList();
            }

            gridProducts.SelectedRows?.Clear();
            gridProducts.DataSource = new C1DataCollectionBindingList(new C1DataCollection<WhStockRow>(shown));
            if (productId > 0) SelectProduct(productId);
        }

        private void SelectProduct(int id)
        {
            for (int r = gridProducts.Rows.Fixed; r < gridProducts.Rows.Count; r++)
            {
                if (gridProducts.GetModelRow<WhStockRow>(r)?.Id != id) continue;
                gridProducts.Row = r;
                gridProducts.ShowCell(r, Math.Max(gridProducts.Col, gridProducts.Cols.Fixed));
                return;
            }
        }

        private async void btnProductRefresh_Click(object sender, EventArgs e) => await LoadStockAsync();

        /// <summary>Встаёт в дереве на узел — прямого родителя текущего товара; товар остаётся текущим.</summary>
        private void btnTreeStruct_Click(object sender, EventArgs e)
        {
            WhStockRow? product = gridProducts.GetModelRow<WhStockRow>(gridProducts.Row);
            if (product == null)
            {
                MessageBox.Show(this, "Выберите товар в списке справа.", "Перейти к узлу товара");
                return;
            }

            int nodeRow = FindCatalogRow(product.ParentId);
            if (nodeRow < 0)
            {
                MessageBox.Show(this, "Узел каталога этого товара не найден в дереве.", "Перейти к узлу товара");
                return;
            }

            Node? node = smartGrid1.Rows[nodeRow].Node;
            for (Node? n = node; n != null; n = n.Parent) n.Row.Visible = true;
            node?.EnsureVisible();
            smartGrid1.Row = nodeRow;                // AfterRowColChange покажет товары узла
            smartGrid1.ShowCell(nodeRow, Math.Max(smartGrid1.Col, smartGrid1.Cols.Fixed));
        }

        #endregion
    }
}
