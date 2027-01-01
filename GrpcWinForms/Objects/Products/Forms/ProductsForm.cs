using GrpcWinForms.Controls.PermissionManager;
using C1.Win.FlexGrid;
using Google.Protobuf.WellKnownTypes;
using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.Product;
using GrpcWinForms.GrpcUtils;
using GrpcWinForms.Models;
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Data;
using System.Drawing;
using System.Linq;
using System.Text;
using System.Threading.Tasks;
using System.Windows.Forms;
using C1.DataCollection;
using C1.DataCollection.BindingList;

namespace GrpcWinForms.Objects.Products.ProductsForm
{
    public partial class ProductsForm : Form
    {
        //private Loader loaderCatalog = new Loader();
        private BindingList<CatalogLine> catalogLines;
        private int maxLevel = 0;


        #region Товары выбранной группы и режим выбора

        /// <summary>Список товаров группы каталога (правая панель).</summary>

        private ToolStripButton btnSelect = null!;
        private int productsRequest;          // номер последнего запроса: ответы на старые отбрасываются
        private int searchRequest;            // то же для отбора узлов каталога по строке поиска

        /// <summary>
        /// Режим выбора товаров (форма открыта модально из строк документа):
        /// кнопка «Выбрать» и Enter в списке товаров выбирают помеченные товары (если пометок нет — текущий),
        /// двойной щелчок — товар под курсором; форма закрывается с DialogResult.OK.
        /// </summary>
        public bool DialogMode { get; set; }

        /// <summary>Выбранные товары: помеченные (выделенные) строки, иначе текущая строка.</summary>
        public List<Product> SelectedProducts { get; private set; } = new();

        #endregion

        protected override string? RightCode => GlobalRights.Products;

        /// <summary>«Редактировать» остаётся: без права карточка открывается для просмотра.</summary>
        protected override void ApplyRights(bool canEdit)
        {
            btnProductNew.Enabled = canEdit;
            btnProductDuplicate.Enabled = canEdit;
            btnProductDelete.Enabled = canEdit;

            // Каталог
            toolStripButtonNew.Enabled = canEdit;
            toolStripButtonDouble.Enabled = canEdit;
            toolStripButtonEdit.Enabled = canEdit;
            toolStripButtonDelete.Enabled = canEdit;
        }

        public ProductsForm()
        {
            InitializeComponent();
            //loaderCatalog.Parent = smartGrid;
            //loaderCatalog.Size = smartGrid.Size;
            //loaderCatalog.Parent = smartGrid1;
            //loaderCatalog.Size = smartGrid1.Size;

            if (LicenseManager.UsageMode == LicenseUsageMode.Designtime) return;
            SetupProducts();
        }

        private void SetupProducts()
        {

            btnSelect = new ToolStripButton("Выбрать")
            {
                Alignment = ToolStripItemAlignment.Right,
                DisplayStyle = ToolStripItemDisplayStyle.Text,
                Visible = false
            };
            btnSelect.Click += (s, e) => SelectAndClose(false);
            toolStrip1.Items.Add(btnSelect);

            // Двойной щелчок по товару: в режиме выбора — выбрать, иначе — изменить товар
            gridProducts.DoubleClick += (s, e) =>
            {
                if (gridProducts.ItemAt<object>(gridProducts.MouseRow) == null) return;       // заголовок, итоги или пустое место
                if (DialogMode) SelectAndClose(true);
                else EditProduct();
            };

            // Enter в списке товаров: помеченные товары, если пометок нет — текущий
            gridProducts.KeyDown += (s, e) =>
            {
                if (!DialogMode || e.KeyCode != Keys.Enter || e.Modifiers != Keys.None) return;
                e.Handled = true;
                e.SuppressKeyPress = true;
                SelectAndClose(false);
            };

            smartGrid1.AfterRowColChange += async (s, e) =>
            {
                if (e.OldRange.r1 != e.NewRange.r1) await LoadProductsAsync();
            };

            // Поиск: Enter в строке поиска — то же, что «Обновить»
            txtName.KeyDown += async (s, e) =>
            {
                if (e.KeyCode != Keys.Enter) return;
                e.SuppressKeyPress = true;
                await ApplySearchAsync();
            };
        }

        #region Поиск товаров

        /// <summary>Строка поиска; пустая — без отбора.</summary>
        private string SearchText => txtName.Text?.Trim() ?? string.Empty;

        /// <summary>
        /// Поиск по строке txtName (LIKE '%строка%' по краткому и полному наименованию):
        /// в каталоге остаются только узлы, в которых есть найденные товары (с их предками),
        /// справа — найденные товары текущего узла. Пустая строка — весь каталог.
        /// </summary>
        private async Task ApplySearchAsync()
        {
            string text = SearchText;
            int request = ++searchRequest;

            if (toolStripButtonPath.Checked) toolStripButtonPath.Checked = false;   // отбор ветки и поиск не совмещаем

            if (text.Length == 0)
            {
                SetCatalogVisible(_ => true);
                await LoadProductsAsync();
                return;
            }

            Utils.SetBusy(true, this);
            try
            {
                var filter = new ProductFilterRequest { CatalogId = 0, NameCode = text, FieldMask = new FieldMask() };
                filter.FieldMask.Paths.AddRange(new[] { "id", "parent_ids" });

                ListProductsResponse response = await GrpcRetry.CallAsync(() =>
                    GrpcClients.GrpcClients.Product.ListProductsAsync(filter).ResponseAsync);
                if (request != searchRequest) return;             // уже запущен другой поиск
                if (response.Result != null && response.Result.Status != Status.Ok)
                    throw new InvalidOperationException(string.IsNullOrWhiteSpace(response.Result.Message)
                        ? "сервер не вернул список товаров" : response.Result.Message);

                // ParentIds товара — цепочка узлов каталога от корня (через запятую)
                var nodeIds = new HashSet<int>();
                foreach (Product product in response.Products)
                    foreach (string part in (product.ParentIds ?? string.Empty).Split(',', StringSplitOptions.RemoveEmptyEntries))
                        if (int.TryParse(part.Trim(), out int id)) nodeIds.Add(id);

                SetCatalogVisible(id => nodeIds.Contains(id));
            }
            catch (Exception ex)
            {
                if (request != searchRequest) return;
                Utils.SetBusy(false, this);
                MessageBox.Show(this, "Ошибка при поиске товаров: " + ex.Message, "Номенклатура",
                    MessageBoxButtons.OK, MessageBoxIcon.Error);
                return;
            }
            finally
            {
                if (request == searchRequest) Utils.SetBusy(false, this);
            }

            await LoadProductsAsync();
        }

        /// <summary>
        /// Видимость узлов каталога по Id узла. Корень «...» виден всегда.
        /// Если текущая строка скрыта, текущей становится корень.
        /// </summary>
        private void SetCatalogVisible(Func<int, bool> visible)
        {
            smartGrid1.BeginUpdate();
            try
            {
                for (int r = smartGrid1.Rows.Fixed; r < smartGrid1.Rows.Count; r++)
                {
                    int id = CatalogId(r);
                    smartGrid1.Rows[r].Visible = id <= 0 || visible(id);
                }

                if (smartGrid1.Row >= smartGrid1.Rows.Fixed && !smartGrid1.Rows[smartGrid1.Row].Visible)
                    smartGrid1.Row = smartGrid1.Rows.Fixed;
            }
            finally
            {
                smartGrid1.EndUpdate();
            }
        }

        /// <summary>Id узла каталога в строке; 0 — корень «...» (у него нет модели каталога).</summary>
        private int CatalogId(int row)
        {
            int id = smartGrid1.GetModelRow<TreeCatalog>(row)?.Id ?? 0;
            return id > 0 ? id : 0;
        }

        #endregion

        /// <summary>Товары правого грида; добавленный и изменённый товар обновляет только свою строку.</summary>
        private System.ComponentModel.BindingList<Product> products = new();

        /// <summary>Поля товара для списка и строк документа (полный товар не нужен, а весь каталог — это тысячи строк).</summary>
        private static readonly string[] ProductListFields = { "id", "name", "name_our", "producer_code", "unit_id", "unit", "parent_id" };

        /// <summary>
        /// Товары узла каталога и всех его детей. Корневая строка «...» — весь каталог (catalog_id = 0).
        /// </summary>
        private async Task LoadProductsAsync()
        {
            int row = smartGrid1.Row;
            if (row < smartGrid1.Rows.Fixed || row >= smartGrid1.Rows.Count) return;

            // У корня «...» нет модели каталога (или Id = 0) — показываем товары всего каталога
            int catalogId = CatalogId(row);

            int request = ++productsRequest;
            Utils.SetBusy(true, gridProducts);
            try
            {
                var filter = new ProductFilterRequest
                {
                    CatalogId = catalogId,
                    NameCode = SearchText,
                    FieldMask = new FieldMask()
                };
                filter.FieldMask.Paths.AddRange(ProductListFields);

                ListProductsResponse response = await GrpcRetry.CallAsync(() =>
                    GrpcClients.GrpcClients.Product.ListProductsAsync(filter).ResponseAsync);
                if (request != productsRequest) return;           // уже выбран другой узел
                if (response.Result != null && response.Result.Status != Status.Ok)
                    throw new InvalidOperationException(string.IsNullOrWhiteSpace(response.Result.Message)
                        ? "сервер не вернул список товаров" : response.Result.Message);

                products = new System.ComponentModel.BindingList<Product>(response.Products.ToList());
                gridProducts.BindList(products);

                // После перехода к узлу товара — снова встать на этот товар
                if (pendingProductId > 0)
                {
                    SelectProduct(pendingProductId);
                    pendingProductId = 0;
                }
            }
            catch (Exception ex)
            {
                if (request == productsRequest)
                    MessageBox.Show(this, "Ошибка при получении товаров: " + ex.Message, "Номенклатура",
                        MessageBoxButtons.OK, MessageBoxIcon.Error);
            }
            finally
            {
                if (request == productsRequest) Utils.SetBusy(false, gridProducts);   // ответ на старый запрос курсор не снимает
            }
        }

        /// <summary>Запоминает выбранные товары и закрывает форму (только в режиме выбора).</summary>
        private void SelectAndClose(bool currentOnly)
        {
            if (!DialogMode) return;

            var rows = new SortedSet<int>();
            if (!currentOnly)
            {
                if (gridProducts.SelectedRows != null)
                    foreach (int r in gridProducts.SelectedRows) rows.Add(r);
                if (rows.Count == 0)
                    foreach (Row r in gridProducts.Rows.Selected) rows.Add(r.Index);
            }
            if (rows.Count == 0 && gridProducts.Row >= gridProducts.Rows.Fixed) rows.Add(gridProducts.Row);

            SelectedProducts = rows
                .Where(r => r >= gridProducts.Rows.Fixed && r < gridProducts.Rows.Count)
                .Select(r => gridProducts.GetModelRow<Product>(r))
                .Where(p => p != null)
                .Select(p => p!)
                .ToList();

            if (SelectedProducts.Count == 0)
            {
                MessageBox.Show(this, "Выберите товар в списке справа.", "Выбор товара");
                return;
            }
            DialogResult = DialogResult.OK;
            Close();
        }

        public async void RefreshProducts()
        {
            //loaderCatalog.ShowLoader();
            Utils.SetBusy(true, this);
            try
            {
                smartGrid1.BeginUpdate();

                CatalogFilterRequest request = new CatalogFilterRequest()
                {
                    Id = 0
                };
                request.FieldMask = new FieldMask();
                request.FieldMask.Paths.Add("id");
                request.FieldMask.Paths.Add("name");
                request.FieldMask.Paths.Add("parent_id");
                request.FieldMask.Paths.Add("parent_ids");
                request.FieldMask.Paths.Add("parent_names");
                request.FieldMask.Paths.Add("is_product_kind");
                request.FieldMask.Paths.Add("is_list");
                request.FieldMask.Paths.Add("type_line");          // 1 — вид товара (в него добавляются товары)

                TreeCatalogResponse response = await GrpcRetry.CallAsync(() =>
                    GrpcClients.GrpcClients.Product.TreeCatalogAsync(request).ResponseAsync);

                BindingList<TreeCatalog> treeCatalogs = new BindingList<TreeCatalog>();

                foreach (var item in response.Catalog)
                    treeCatalogs.Add(new TreeCatalog()
                    {
                        Id = item.Id,
                        Name = item.Name,
                        ParentId = item.ParentId,
                        ParentIds = item.ParentIds,
                        ParentNames = item.ParentNames,
                        IsProductKind = item.TypeLine == 1
                    });

                smartGrid1.BuildTree(treeCatalogs);
                searchPending = SearchText.Length > 0;      // дерево построено заново — повторить отбор по поиску

                // Находим максимальный уровень среди всех строк, которые являются узлами
                toolStripButtonLevels.DropDownItems.Clear();
                int maxLevel = smartGrid1.GetDepth();

                for (int i = 1; i <= maxLevel; i++)
                {
                    var levelItem = new ToolStripMenuItem($"Уровень {i}");
                    int level = i; // Локальная копия для замыкания
                    levelItem.Click += (s, e) =>
                    {
                        smartGrid1.BeginUpdate();
                        smartGrid1.ExpandByLevel(level);
                        smartGrid1.EndUpdate();
                    };
                    toolStripButtonLevels.DropDownItems.Add(levelItem);
                }
                toolStripButtonLevels.Click += (s, e) =>
                {
                    smartGrid1.BeginUpdate();
                    smartGrid1.ExpandByLevel(1);
                    smartGrid1.EndUpdate();
                };

                //smartGrid.Footers.Descriptions[0].Aggregates[0].Expression = "Count([Id])";
                smartGrid1.EndUpdate();
            }
            catch (Exception ex)
            {
                MessageBox.Show(ex.Message, "Error", MessageBoxButtons.OK, MessageBoxIcon.Error);
            }
            Utils.SetBusy(false, this);
            //loaderCatalog.HideLoader();

            if (searchPending)
            {
                searchPending = false;
                await ApplySearchAsync();
            }
        }

        private bool searchPending;

        private async void ProductsForm_Load(object sender, EventArgs e)
        {
            if (DialogMode)
            {
                btnSelect.Visible = true;
                gridProducts.KeyActionEnter = KeyActionEnum.None;   // Enter не переходит на следующую строку, а выбирает
                Text = "Выбор товаров";
            }
            RefreshProducts();
        }

        private void toolStripButtonRefresh_Click(object sender, EventArgs e)
        {
            RefreshProducts();
        }

        private void toolStripButtonPath_Click(object sender, EventArgs e)
        {
            if (!toolStripButtonPath.Checked)
            {
                smartGrid1.BeginUpdate();
                foreach (var row in smartGrid1.Rows.Cast<Row>())
                    if (row.IsNode) row.Visible = true;
                smartGrid1.EndUpdate();
            }
            else
            {
                IsolateCurrentBranch(smartGrid1);
            }

        }

        private void IsolateCurrentBranch(SmartLib.SmartGrid grid)
        {
            if (grid.Row < grid.Rows.Fixed) return;

            Node selectedNode = grid.Rows[grid.Row].Node;
            if (selectedNode == null) return;

            grid.BeginUpdate();
            try
            {
                // Используем HashSet для индексов строк (самый быстрый способ в .NET 8)
                var visibleRowIndices = new HashSet<int>();

                // 1. Добавляем индекс текущей строки
                visibleRowIndices.Add(selectedNode.Row.Index);

                // 2. Добавляем индексы всех предков (вверх)
                Node parent = selectedNode.Parent;
                while (parent != null)
                {
                    visibleRowIndices.Add(parent.Row.Index);
                    parent = parent.Parent;
                }

                // 3. Добавляем индексы всех потомков (вниз)
                AddChildrenRowIndices(selectedNode, visibleRowIndices);

                // 4. Проходим по всем строкам и меняем видимость
                for (int i = grid.Rows.Fixed; i < grid.Rows.Count; i++)
                {
                    // Теперь сравниваем целые числа (индексы), это сработает на 100%
                    grid.Rows[i].Visible = visibleRowIndices.Contains(i);
                }
            }
            finally
            {
                grid.EndUpdate();
            }
        }

        private void AddChildrenRowIndices(Node node, HashSet<int> indices)
        {
            foreach (Node child in node.Nodes)
            {
                indices.Add(child.Row.Index);
                if (child.Nodes.Length > 0)
                {
                    AddChildrenRowIndices(child, indices);
                }
            }
        }

        private void btnProductNew_Click(object sender, EventArgs e)
        {
            NewProduct();
        }

        private void btnProductDuplicate_Click(object sender, EventArgs e)
        {
            DuplicateProduct();
        }

        private void btnProductEdit_Click(object sender, EventArgs e)
        {
            EditProduct();
        }

        #region Добавление и изменение товара

        /// <summary>Новый товар в текущем виде товара каталога (форма ProductForm); в списке — новая строка перед текущей.</summary>
        private void NewProduct()
        {
            TreeCatalog? node = smartGrid1.GetModelRow<TreeCatalog>(smartGrid1.Row);
            if (node == null || !node.IsProductKind)
            {
                MessageBox.Show(this, "Встаньте в каталоге на вид товара, в который нужно добавить товар.", "Новый товар",
                    MessageBoxButtons.OK, MessageBoxIcon.Information);
                return;
            }

            using var form = GrpcWinForms.Objects.Products.Forms.ProductForm.ForNew(node.Id, node.ParentNames);
            form.StartPosition = FormStartPosition.CenterParent;
            if (form.ShowDialog(this) != DialogResult.OK || form.SavedProduct == null) return;

            gridProducts.InsertBeforeCurrent(products, form.SavedProduct);
        }

        /// <summary>Копия текущего товара в том же виде товара; в списке — новая строка перед текущей.</summary>
        private void DuplicateProduct()
        {
            Product? product = gridProducts.GetModelRow<Product>(gridProducts.Row);
            if (product == null)
            {
                MessageBox.Show(this, "Выберите товар в списке справа.", "Товар", MessageBoxButtons.OK, MessageBoxIcon.Information);
                return;
            }

            using var form = GrpcWinForms.Objects.Products.Forms.ProductForm.ForCopy(product.Id);
            form.StartPosition = FormStartPosition.CenterParent;
            if (form.ShowDialog(this) != DialogResult.OK || form.SavedProduct == null) return;

            gridProducts.InsertBeforeCurrent(products, form.SavedProduct);
        }

        /// <summary>Изменение текущего товара (форма ProductForm); в списке обновляется только его строка.</summary>
        private void EditProduct()
        {
            Product? product = gridProducts.GetModelRow<Product>(gridProducts.Row);
            if (product == null)
            {
                MessageBox.Show(this, "Выберите товар в списке справа.", "Товар", MessageBoxButtons.OK, MessageBoxIcon.Information);
                return;
            }

            using var form = GrpcWinForms.Objects.Products.Forms.ProductForm.ForEdit(product.Id);
            form.ViewOnly = !CanEdit;
            form.StartPosition = FormStartPosition.CenterParent;
            if (form.ShowDialog(this) != DialogResult.OK || form.SavedProduct == null) return;

            gridProducts.ReplaceItem(products, product, form.SavedProduct);
        }

        #endregion

        private void btnProductDelete_Click(object sender, EventArgs e)
        {
            MessageBox.Show("Метод не реализован");
        }

        private async void btnProductRefresh_Click(object sender, EventArgs e)
        {
            await ApplySearchAsync();
        }

        // Грид товаров привязан к Product через C1DataCollectionBindingList (сортировка по заголовку колонки).
        // Name (краткое наименование), NameOur (полное; пустое сервер заменяет кратким), ProducerCode и Id —
        // свойства Product. UnitName — несвязанная колонка (Unit — вложенное сообщение), по ней сортировки нет.
        private void gridProducts_GetUnboundValue(object sender, UnboundValueEventArgs e)
        {
            Product? product = gridProducts.GetModelRow<Product>(e.Row);

            if (product == null) return;

            if (gridProducts.Cols[e.Col].Name == "UnitName")
                e.Value = product.Unit == null ? string.Empty
                          : !string.IsNullOrWhiteSpace(product.Unit.Rem) ? product.Unit.Rem : product.Unit.Short;
        }

        #region Перейти к узлу товара

        /// <summary>Товар, который нужно выбрать в списке после его перезагрузки (0 — не нужно).</summary>
        private int pendingProductId;

        /// <summary>
        /// Позиционирование в дереве каталога на узле — прямом родителе текущего товара.
        /// Если узел скрыт отбором или свёрнут, он с предками показывается. Справа загружаются
        /// товары узла, текущий товар снова выбирается.
        /// </summary>
        private void btnTreeStruct_Click(object sender, EventArgs e)
        {
            Product? product = gridProducts.GetModelRow<Product>(gridProducts.Row);
            if (product == null || product.ParentId <= 0)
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

            if (smartGrid1.Row == nodeRow) return;
            pendingProductId = product.Id;          // AfterRowColChange перезагрузит товары узла
            smartGrid1.Row = nodeRow;
            smartGrid1.ShowCell(nodeRow, Math.Max(smartGrid1.Col, smartGrid1.Cols.Fixed));
        }

        /// <summary>Строка дерева каталога с узлом id; -1 — нет.</summary>
        private int FindCatalogRow(int id)
        {
            for (int r = smartGrid1.Rows.Fixed; r < smartGrid1.Rows.Count; r++)
                if (CatalogId(r) == id) return r;
            return -1;
        }

        /// <summary>Делает текущей строку товара id в списке товаров (если он есть в списке).</summary>
        private void SelectProduct(int id)
        {
            for (int r = gridProducts.Rows.Fixed; r < gridProducts.Rows.Count; r++)
            {
                if (gridProducts.GetModelRow<Product>(r)?.Id != id) continue;
                gridProducts.Row = r;
                gridProducts.ShowCell(r, Math.Max(gridProducts.Col, gridProducts.Cols.Fixed));
                return;
            }
        }

        #endregion
    }

    public class TreeCatalog : SmartLib.ITreeData
    {
        public int Id { get; set; }
        public string Name { get; set; }
        public int ParentId { get; set; }
        public string ParentIds { get; set; }
        public string ParentNames { get; set; }
        public bool IsProductKind { get; set; }
        public bool IsList { get; set; }
    }
}
