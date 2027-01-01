using C1.DataCollection;
using C1.DataCollection.BindingList;
using C1.Win.FlexGrid;
using GrpcWinForms.Controls.PermissionManager;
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
    /// текущего узла и вложенных: наличие, бронь и свободное количество на начало и конец периода, приход и расход.
    /// Отбор: период (дни включительно; операции позже текущего момента не учитываются), склад или место хранения, наименование, «Только с остатком» (в дереве остаются узлы
    /// с найденными товарами). Обновляется сама, когда ордер изменил остатки (WhStockEventService). Остатки читаются одним запросом; переход по дереву сервер не вызывает.
    /// Нижняя панель (сначала свёрнута) — операции и брони текущего товара. Склады — только доступные пользователю.
    /// Выбор товара в документ — SetupSelection и ShowDialog: строка на каждый склад и место, результат — SelectedProducts.
    /// </summary>
    public partial class WhStockForm : Form
    {
        private const string Caption = "Остатки";
        private const string TransferRight = "WhStock.TRANSFER";     // действие «Перенести остатки»

        private List<WhStockRow> rows = new();                       // остатки по текущему отбору, весь каталог
        private readonly Dictionary<int, int> parents = new();       // узел каталога → родитель
        private bool placesReady;                                    // дерево складов построено
        private string appliedName = string.Empty;                   // наименование, по которому сделан отбор
        private int placeId;                                         // выбранный склад или место; 0 — все
        private DateTime dateFrom = new(DateTime.Today.Year, DateTime.Today.Month, 1);   // период, за который показаны остатки
        private DateTime dateTo = DateTime.Today;
        private bool endsToday = true;                               // период по сегодня: после полуночи конец сдвигается сам
        private int stockRequest;                                    // номер последнего запроса: старые ответы отбрасываются
        private DateTime? confirmedAt;                               // на какой момент остатки подтверждены
        private bool selectionMode;                                  // форма открыта для выбора товара в документ
        private (int Product, int Place, DateTime From, DateTime To, int Request) operationsShown;   // что показано в панели операций
        private bool treeUpdating;                                   // дерево перестраивается: список обновим один раз в конце

        public WhStockForm()
        {
            InitializeComponent();
            if (LicenseManager.UsageMode == LicenseUsageMode.Designtime) return;

            smartGrid1.AfterRowColChange += (s, e) =>
            {
                if (!treeUpdating && e.OldRange.r1 != e.NewRange.r1) ShowProducts();
            };
            gridProducts.AfterRowColChange += (s, e) =>
            {
                if (!productsUpdating && e.OldRange.r1 != e.NewRange.r1) ShowOperations();
            };
            // Режим выбора: двойной щелчок — товар под курсором, Enter — помеченные, а без пометок — текущий
            gridProducts.DoubleClick += (s, e) =>
            {
                if (selectionMode && gridProducts.ItemAt<WhStockRow>(gridProducts.MouseRow) is { } row) SelectAndClose(new List<WhStockRow> { row });
            };
            gridProducts.KeyDown += (s, e) =>
            {
                if (!selectionMode || e.KeyCode != Keys.Enter || e.Modifiers != Keys.None) return;
                e.Handled = true;
                e.SuppressKeyPress = true;
                SelectAndClose();
            };
            txtName.KeyDown += async (s, e) =>
            {
                if (e.KeyCode != Keys.Enter) return;
                e.SuppressKeyPress = true;
                await LoadStockAsync();
            };
            // Свёрнутая панель C1 — это Visible = false (стрелка на разделителе остаётся). Свойство Collapsed
            // здесь обманчиво: оно повторяет Visible, и Collapsed = true панель разворачивает.
            // Операции читаются, только пока панель развёрнута
            c1SplitterPanel3.Visible = false;
            c1SplitterPanel3.VisibleChanged += (s, e) => { if (IsHandleCreated) BeginInvoke(new Action(ShowOperations)); };

            periodBox.Period.SetPeriod(dateFrom, dateTo);
            // Начало и конец меняются по очереди: BeginInvoke — чтобы применить их вместе
            periodBox.TextChanged += (s, e) => { if (IsHandleCreated) BeginInvoke(new Action(ApplyPeriod)); };
            checkOnlyPresent.CheckedChanged += async (s, e) => { if (parents.Count > 0) await LoadStockAsync(); };
            tbPlace.TreeView.SelectionChanged += async (s, e) =>
            {
                if (!placesReady) return;
                int id = SelectedPlaceId();
                if (id == placeId) return;
                placeId = id;
                await LoadStockAsync();
            };
        }

        #region Выбор товара в документ

        /// <summary>Выбранные строки: товар и место, где он лежит.</summary>
        [Browsable(false), DesignerSerializationVisibility(DesignerSerializationVisibility.Hidden)]
        public List<WhStockRow> SelectedProducts { get; private set; } = new();

        /// <summary>
        /// Готовит форму к выбору товара (до ShowDialog). Период — от даты документа на 30 дней; позже текущего
        /// момента остатки не считаются. warehouseId — склад, который открывается первым (0 — все доступные).
        /// </summary>
        public void SetupSelection(DateTime documentDate, int warehouseId, bool onlyPresent)
        {
            selectionMode = true;
            Text = "Выбор товара из остатков";
            dateFrom = documentDate.Date;
            dateTo = dateFrom.AddDays(30);
            endsToday = false;
            periodBox.Period.SetPeriod(dateFrom, dateTo);
            placeId = warehouseId;
            checkOnlyPresent.Checked = onlyPresent;

            btnSelect.Visible = true;
            btnTransfer.Visible = false;
            c1SplitterPanel3.Collapsible = false;                    // без панели операций: строка — одно место, а они по складу
            gridProducts.KeyActionEnter = KeyActionEnum.None;        // Enter выбирает, а не переходит на следующую строку
            gridProducts.Cols[nameof(WhStockRow.WarehouseName)].Visible = true;
            gridProducts.Cols[nameof(WhStockRow.PlaceName)].Visible = true;
            // Строка — одно место, а бронь ведётся по складу
            foreach (string name in new[] { nameof(WhStockRow.BeginReservedQty), nameof(WhStockRow.ReservedQty) })
                gridProducts[1, gridProducts.Cols[name].Index] = "Бронь склада";
            foreach (string name in new[] { nameof(WhStockRow.BeginFreeQty), nameof(WhStockRow.FreeQty) })
                gridProducts[1, gridProducts.Cols[name].Index] = "Свободно на складе";
        }

        private void btnSelect_Click(object? sender, EventArgs e) => SelectAndClose();

        private void SelectAndClose(List<WhStockRow>? products = null)
        {
            products ??= gridProducts.MarkedItems<WhStockRow>();
            if (products.Count == 0 && gridProducts.ItemAt<WhStockRow>(gridProducts.Row) is { } current) products.Add(current);
            if (products.Count == 0)
            {
                MessageBox.Show(this, "Выберите товар в списке справа.", Text);
                return;
            }
            SelectedProducts = products;
            DialogResult = DialogResult.OK;
            Close();
        }

        #endregion

        private async void WhStockForm_Load(object sender, EventArgs e)
        {
            WhStockEventService.Instance.WhStockChanged += OnWhStockChanged;
            FormClosed += (s, a) => WhStockEventService.Instance.WhStockChanged -= OnWhStockChanged;
            Disposed += (s, a) => WhStockEventService.Instance.WhStockChanged -= OnWhStockChanged;     // форма не показана (нет прав)

            await LoadPlacesAsync();
            await LoadCatalogAsync();
            if (IsDisposed || selectionMode) return;
            bool canTransfer = await Rights.CanEditAsync(this, TransferRight);
            if (!IsDisposed) btnTransfer.Enabled = canTransfer;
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
                tbPlace.BuildTree(places);           // корень «...» — все доступные склады
                if (selectionMode)
                {
                    TreePlace? place = places.FirstOrDefault(p => p.Id > 0 && p.Id == placeId);
                    if (place != null) tbPlace.InitialNode = place;
                    else placeId = 0;                // склад документа не указан или недоступен
                }
                else placeId = SelectedPlaceId();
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
            if (endsToday && dateTo != DateTime.Today)             // форма открыта со вчерашнего дня
            {
                dateTo = DateTime.Today;
                periodBox.Period.SetPeriod(dateFrom, dateTo);
            }

            int request = ++stockRequest;
            Utils.SetBusy(true, this);
            try
            {
                (List<WhStockRow> loaded, DateTime? confirmed) = await WhStockRepository.ListAsync(
                    dateFrom, dateTo, placeId, appliedName, checkOnlyPresent.Checked, byLocation: selectionMode);
                if (request != stockRequest || IsDisposed) return;       // уже запущен другой запрос

                rows = loaded;
                confirmedAt = confirmed;
                lblConfirmed.Text = confirmed == null ? "Остатки не подтверждались" : $"Подтверждены на {confirmed:dd.MM.yyyy}";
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

        /// <summary>Применяет период из поля, если он изменился.</summary>
        private async void ApplyPeriod()
        {
            if (IsDisposed) return;
            DateTime from = periodBox.Period.From.Date, to = periodBox.Period.To.Date;
            if (from > to) (from, to) = (to, from);
            if (from == dateFrom && to == dateTo) return;

            dateFrom = from;
            dateTo = to;
            endsToday = to == DateTime.Today;
            await LoadStockAsync();
        }

        /// <summary>Выбранный склад или место; 0 — «...» или ничего не выбрано.</summary>
        private int SelectedPlaceId()
        {
            ITreeBoxData? place = tbPlace.SelectedNode;
            return place != null && place.Id > 0 ? place.Id : 0;
        }

        #endregion

        #region Перенос остатков

        /// <summary>
        /// «Перенести остатки»: подтверждённые остатки всех складов — на конец выбранного дня, вперёд или назад.
        /// Отбор формы на перенос не влияет.
        /// </summary>
        private async void btnTransfer_Click(object sender, EventArgs e)
        {
            DateTime? date = WhStockTransferForm.ChooseDate(this, confirmedAt);
            if (date == null) return;

            const string caption = "Перенос остатков";
            string? error = null;
            string report = string.Empty;
            using (Utils.Busy(this))
            {
                try
                {
                    var result = await WhStockRepository.TransferAsync(date.Value);
                    report = $"Остатки подтверждены на конец дня {result.Confirmed:dd.MM.yyyy}"
                        + (result.Previous == null ? "." : $" (было {result.Previous:dd.MM.yyyy}).")
                        + $"{Environment.NewLine}Записано остатков: {result.Count}, вместе с нулевыми."
                        + (result.Negative == 0 ? string.Empty
                            : $"{Environment.NewLine}{Environment.NewLine}Отрицательных остатков: {result.Negative}. Проверьте документы до этой даты.");
                }
                catch (Exception ex)
                {
                    error = ex.Message;
                }
            }
            if (IsDisposed) return;
            if (error != null)
            {
                MessageBox.Show(this, "Остатки не перенесены: " + error, caption, MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return;
            }
            WhStockEventService.Instance.RaiseWhStockChanged(0);      // перечитывает и эту форму
            MessageBox.Show(this, report, caption, MessageBoxButtons.OK, MessageBoxIcon.Information);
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
            WhStockRow? product = gridProducts.GetModelRow<WhStockRow>(gridProducts.Row);

            List<WhStockRow> shown = rows;
            if (nodeId > 0)
            {
                HashSet<int> nodes = parents.Keys.Where(id => PathOf(id).Contains(nodeId)).ToHashSet();
                shown = rows.Where(r => nodes.Contains(r.ParentId)).ToList();
            }

            productsUpdating = true;
            try
            {
                gridProducts.BindList(shown);
                if (product != null) SelectProduct(product.Id, product.LocationId);
            }
            finally
            {
                productsUpdating = false;
            }
            ShowOperations();
        }

        private bool productsUpdating;       // список заполняется: операции покажем один раз в конце

        /// <summary>Операции текущего товара в нижней панели, если она развёрнута. Показанное повторно не читается.</summary>
        private async void ShowOperations()
        {
            if (IsDisposed || selectionMode || !c1SplitterPanel3.Visible) return;
            WhStockRow? product = gridProducts.ItemAt<WhStockRow>(gridProducts.Row);
            var wanted = (product?.Id ?? 0, placeId, dateFrom, dateTo, stockRequest);
            if (wanted.Equals(operationsShown)) return;
            operationsShown = wanted;
            c1SplitterPanel3.Text = product == null ? "Операции и бронь"
                : $"Операции и бронь: {product.Name}" + (product.ReservedQty == null ? "  (бронь ведётся по складу, а не по месту)" : string.Empty);
            await operationsView.ShowProductAsync(product, placeId, dateFrom, dateTo);
        }

        private void SelectProduct(int id, int locationId)
        {
            for (int r = gridProducts.Rows.Fixed; r < gridProducts.Rows.Count; r++)
            {
                if (gridProducts.GetModelRow<WhStockRow>(r) is not { } row || row.Id != id || row.LocationId != locationId) continue;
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
