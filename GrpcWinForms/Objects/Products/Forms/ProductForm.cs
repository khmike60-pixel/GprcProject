﻿using C1.Win.Input;
using GrpcCommonNet.Library.Common;
using GrpcWinForms.Models;
using GrpcWinForms.Objects.Products.Repositories;
using System.ComponentModel;

namespace GrpcWinForms.Objects.Products.Forms
{
    /// <summary>
    /// Добавление и изменение товара каталога (модальная форма).
    /// Новый товар — в виде товара каталога (<see cref="ForNew"/>), изменение — по Id (<see cref="ForEdit"/>).
    /// Группа и вид только показываются. Торговая марка и производитель связаны: при выборе марки
    /// подставляется её производитель, а при выбранном производителе в списке только его марки.
    /// Префикс производителя только показывается; «Генерировать код» — наш артикул = префикс + «=» + артикул производителя.
    /// Единица, марка и производитель — пока обычные списки (C1ComboBox), позже — SmartBox.
    /// </summary>
    public partial class ProductForm : Form
    {
        private int productId;                 // 0 — новый товар
        private int parentId;                  // вид товара (для нового)
        private string parentPath = string.Empty;

        private List<Contragent> producers = new();
        private List<Trademark> trademarks = new();
        private bool updating;                 // заполнение списков из кода — без реакции на выбор

        /// <summary>Сохранённый товар (после OK).</summary>
        public Product? SavedProduct { get; private set; }

        public ProductForm()
        {
            InitializeComponent();
            if (LicenseManager.UsageMode == LicenseUsageMode.Designtime) return;

            txtGroupProduct.ReadOnly = txtKindProduct.ReadOnly = txtPrefix.ReadOnly = true;
            txtGroupProduct.TabStop = txtKindProduct.TabStop = txtPrefix.TabStop = false;

            cbTypeProduct.Items.Add(new ComboBoxItem { DisplayText = "Товар", Value = (int)TypeProduct.Goods });
            cbTypeProduct.Items.Add(new ComboBoxItem { DisplayText = "Услуга", Value = (int)TypeProduct.Service });
            cbTypeProduct.Items.Add(new ComboBoxItem { DisplayText = "Наша продукция", Value = (int)TypeProduct.OurProduct });
            cbTypeProduct.SelectedIndex = 0;

            foreach (C1ComboBox box in new[] { cbUnit, cbTrademark, cbProducer })
            {
                box.AutoCompleteMode = AutoCompleteMode.SuggestAppend;
                box.AutoCompleteSource = AutoCompleteSource.ListItems;
                box.AutoSuggestMode = AutoSuggestMode.StartsWith;
            }

            cbProducer.SelectedIndexChanged += (s, e) => OnProducerChanged();
            cbTrademark.SelectedIndexChanged += (s, e) => OnTrademarkChanged();
            btnGenetation.Click += (s, e) => GenerateOurCode();
            btnOk.Click += async (s, e) => await SaveAsync();
            btnCancel.Click += (s, e) => { DialogResult = DialogResult.Cancel; Close(); };
            CancelButton = btnCancel;

            Load += async (s, e) => await LoadFormAsync();
        }

        /// <summary>Новый товар в виде товара каталога: parentPath — ParentMCodes вида (путь с самим видом).</summary>
        public static ProductForm ForNew(int kindId, string kindPath) =>
            new ProductForm { parentId = kindId, parentPath = kindPath ?? string.Empty, Text = "Новый товар" };

        /// <summary>Изменение товара.</summary>
        public static ProductForm ForEdit(int id) => new ProductForm { productId = id, Text = "Товар" };

        #region Загрузка

        private async Task LoadFormAsync()
        {
            Utils.SetBusy(true, this);
            try
            {
                Task<List<Unit>> unitsTask = ProductsRepository.ListUnitsAsync();
                Task<List<Contragent>> producersTask = ProductsRepository.ListProducersAsync();
                Task<List<Trademark>> trademarksTask = ProductsRepository.ListTrademarksAsync();
                Task<Product>? productTask = productId > 0 ? ProductsRepository.GetAsync(productId) : null;

                List<Unit> units = await unitsTask;
                producers = await producersTask;
                trademarks = await trademarksTask;
                Product? product = productTask == null ? null : await productTask;

                updating = true;
                try
                {
                    FillUnits(units);
                    FillProducers();
                    FillTrademarks(0);

                    if (product == null)
                        ShowPath(parentPath);
                    else
                        ShowProduct(product);
                }
                finally
                {
                    updating = false;
                }
            }
            catch (Exception ex)
            {
                Utils.SetBusy(false, this);
                MessageBox.Show(this, "Ошибка при загрузке товара: " + ex.Message, Text, MessageBoxButtons.OK, MessageBoxIcon.Error);
                DialogResult = DialogResult.Cancel;
                Close();
            }
            finally
            {
                Utils.SetBusy(false, this);
            }
        }

        private void ShowProduct(Product product)
        {
            parentId = product.ParentId;
            // ParentMCodes товара включает сам товар — путь вида без последнего элемента
            List<string> parts = PathParts(product.ParentNames);
            if (parts.Count > 0) parts.RemoveAt(parts.Count - 1);
            ShowPath(string.Join("   /   ", parts));

            SelectByValue(cbTypeProduct, (int)product.Type);
            SelectByValue(cbUnit, (int)(product.UnitId != 0 ? product.UnitId : product.Unit?.Id ?? 0));

            int producerId = product.Vendor?.Id ?? 0;
            SelectByValue(cbProducer, producerId);
            FillTrademarks(producerId);
            SelectByValue(cbTrademark, product.TrademarkId);
            txtPrefix.Value = ProducerPrefix(producerId);

            txtShort.Value = product.Name;
            txtName.Value = product.NameOur;
            txtArticleVendor.Value = product.ProducerCode;
            txtArcicleOur.Value = product.OurCode;
        }

        /// <summary>Группа — путь до вида, вид — последний элемент пути вида.</summary>
        private void ShowPath(string kindPath)
        {
            List<string> parts = PathParts(kindPath);
            txtKindProduct.Value = parts.Count > 0 ? parts[^1] : string.Empty;
            txtGroupProduct.Value = parts.Count > 1 ? string.Join(" / ", parts.Take(parts.Count - 1)) : string.Empty;
        }

        private static List<string> PathParts(string? path) =>
            (path ?? string.Empty).Split('/', StringSplitOptions.RemoveEmptyEntries)
                .Select(p => p.Trim())
                .Where(p => p.Length > 0)
                .ToList();

        #endregion

        #region Списки

        private void FillUnits(List<Unit> units)
        {
            cbUnit.Items.Clear();
            foreach (Unit unit in units.OrderBy(u => u.Short))
            {
                string text = string.IsNullOrWhiteSpace(unit.Rem) || unit.Rem == unit.Short ? unit.Short : $"{unit.Short} ({unit.Rem})";
                cbUnit.Items.Add(new ComboBoxItem { DisplayText = text, Value = unit.Id });
            }
        }

        private void FillProducers()
        {
            cbProducer.Items.Clear();
            cbProducer.Items.Add(new ComboBoxItem { DisplayText = string.Empty, Value = 0 });
            foreach (Contragent producer in producers)
                cbProducer.Items.Add(new ComboBoxItem { DisplayText = producer.Name, Value = producer.Id });
        }

        /// <summary>Торговые марки: при выбранном производителе — только его.</summary>
        private void FillTrademarks(int producerId)
        {
            int selected = SelectedValue(cbTrademark);
            cbTrademark.Items.Clear();
            cbTrademark.Items.Add(new ComboBoxItem { DisplayText = string.Empty, Value = 0 });
            foreach (Trademark trademark in trademarks.Where(t => producerId == 0 || t.ProducerId == producerId))
                cbTrademark.Items.Add(new ComboBoxItem { DisplayText = trademark.Name, Value = trademark.Id });
            SelectByValue(cbTrademark, selected);              // марки другого производителя в списке нет — выбор снимается
        }

        private void OnProducerChanged()
        {
            if (updating) return;
            updating = true;
            try
            {
                int producerId = SelectedValue(cbProducer);
                txtPrefix.Value = ProducerPrefix(producerId);
                FillTrademarks(producerId);
            }
            finally
            {
                updating = false;
            }
        }

        private void OnTrademarkChanged()
        {
            if (updating) return;
            Trademark? trademark = trademarks.FirstOrDefault(t => t.Id == SelectedValue(cbTrademark));
            if (trademark == null || trademark.ProducerId <= 0 || trademark.ProducerId == SelectedValue(cbProducer)) return;

            updating = true;
            try
            {
                // Производитель марки
                SelectByValue(cbProducer, trademark.ProducerId);
                txtPrefix.Value = ProducerPrefix(trademark.ProducerId);
                FillTrademarks(trademark.ProducerId);
                SelectByValue(cbTrademark, trademark.Id);
            }
            finally
            {
                updating = false;
            }
        }

        private string ProducerPrefix(int producerId) =>
            producers.FirstOrDefault(p => p.Id == producerId)?.Prefix?.Trim() ?? string.Empty;

        private static int SelectedValue(C1ComboBox box) =>
            box.SelectedItem?.Value is object value ? Convert.ToInt32(value) : 0;

        private static void SelectByValue(C1ComboBox box, int value)
        {
            for (int i = 0; i < box.Items.Count; i++)
            {
                if (box.Items[i].Value is object v && Convert.ToInt32(v) == value)
                {
                    box.SelectedIndex = i;
                    return;
                }
            }
            box.SelectedIndex = -1;
        }

        #endregion

        #region Наш артикул и сохранение

        /// <summary>Наш артикул = префикс производителя + «=» + артикул производителя (без префикса — артикул производителя).</summary>
        private void GenerateOurCode()
        {
            string producerCode = (txtArticleVendor.Text ?? string.Empty).Trim();
            if (producerCode.Length == 0)
            {
                MessageBox.Show(this, "Укажите артикул производителя.", Text, MessageBoxButtons.OK, MessageBoxIcon.Information);
                txtArticleVendor.Focus();
                return;
            }
            string prefix = ProducerPrefix(SelectedValue(cbProducer));
            txtArcicleOur.Value = prefix.Length > 0 ? $"{prefix}={producerCode}" : producerCode;
        }

        private async Task SaveAsync()
        {
            string shortName = (txtShort.Text ?? string.Empty).Trim();
            string fullName = (txtName.Text ?? string.Empty).Trim();
            int unitId = SelectedValue(cbUnit);

            string? error =
                fullName.Length == 0 ? "Укажите полное наименование." :
                shortName.Length == 0 ? "Укажите краткое наименование." :
                unitId == 0 ? "Выберите единицу измерения." : null;
            if (error != null)
            {
                MessageBox.Show(this, error, Text, MessageBoxButtons.OK, MessageBoxIcon.Information);
                return;
            }

            int producerId = SelectedValue(cbProducer);
            var product = new Product
            {
                Id = productId,
                ParentId = parentId,
                Name = shortName,
                NameOur = fullName,
                Type = (TypeProduct)SelectedValue(cbTypeProduct),
                UnitId = unitId,
                TrademarkId = SelectedValue(cbTrademark),
                ProducerCode = (txtArticleVendor.Text ?? string.Empty).Trim(),
                OurCode = (txtArcicleOur.Text ?? string.Empty).Trim()
            };
            if (producerId > 0) product.Vendor = new Contragent { Id = producerId };

            btnOk.Enabled = false;
            Utils.SetBusy(true, this);
            try
            {
                SavedProduct = productId > 0
                    ? await ProductsRepository.UpdateAsync(product, ProductsRepository.FormFields)
                    : await ProductsRepository.CreateAsync(product);
            }
            catch (Exception ex)
            {
                Utils.SetBusy(false, this);
                MessageBox.Show(this, ex.Message, "Товар не сохранён", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return;
            }
            finally
            {
                Utils.SetBusy(false, this);
                btnOk.Enabled = true;
            }

            DialogResult = DialogResult.OK;
            Close();
        }

        #endregion
    }
}
