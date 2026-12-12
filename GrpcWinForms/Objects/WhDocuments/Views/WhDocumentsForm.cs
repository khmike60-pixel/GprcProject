using C1.Win.FlexGrid;
using C1.Win.TreeView;
using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.Geolocation;
using GrpcWinForms.Controls.TreeBox;
using GrpcWinForms.Objects.DocumentTypes.Models;
using GrpcWinForms.Objects.WhDocuments.Models;
using GrpcWinForms.Objects.WhDocuments.Presenters;
using GrpcWinForms.Objects.WhDocuments.WhDocumentView;
using GrpcWinForms.Objects.Stocks.Repositories;


//using GrpcWinForms.Objects.WhDocuments.Repositories;
using SmartLib;
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Data;
using System.Drawing;
using System.Linq;
using System.Numerics;
using System.Text;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace GrpcWinForms.Objects.WhDocuments.Views
{
    public partial class WhDocumentsForm : Form, IWhDocuments
    {
        private WhDocumentsPresenter _presenter;


        #region Общие Свойства интерфейса
        public bool DialogMode { get; set; }
        public BindingList<WhDocument> Documents { get; set; }
        public int Row { get; set; }
        public IList<int> SelectedRows { get; set; }

        #endregion

        #region Свойства зоны фильтрации
        public PeriodBox Period { get; set; }
        public Contragent ContragentTo { get; set; }
        public Contragent ContragentFrom { get; set; }
        public TreeBox StockTo { get; set; }
        public Stock StockFrom { get; set; }
        public DocumentType Type { get; set; }
        public string Number { get; set; }
        Stock IWhDocuments.StockTo { get; set; }
        public Place PlaceTo { get; set; }
        public Place PlaceFrom { get; set; }

        #endregion

        public event EventHandler? CreateRequested;
        public event EventHandler? EditRequested;

        public WhDocumentsForm()
        {
            InitializeComponent();
            if (LicenseManager.UsageMode == LicenseUsageMode.Designtime) return;
            _presenter = new WhDocumentsPresenter(this);
            Setup();

            NewToolStripButton.Click += (s, e) => CreateRequested?.Invoke(this, EventArgs.Empty);
            EditToolStripButton.Click += (s, e) => EditRequested?.Invoke(this, EventArgs.Empty);
            gridStockOperation.DoubleClick += gridStockOperation_DoubleClick;

        }

        private void Setup()
        {
            if (LicenseManager.UsageMode == LicenseUsageMode.Designtime) return;

            if (Period == null)
            {
                Period = new PeriodBox();
                Period.Period.SetPeriod(DateTime.Now.AddDays(-90), DateTime.Now);
            }
        }

        private async void WhDocumentsForm_Load(object sender, EventArgs e)
        {
            // Фильтрация по типу документа
            if (Type == null) Type = new DocumentType() { Code = "WhDocuments" };
            List<TreeWhDocType> treeWhDocTypes = await _presenter.GetChildsWhDocTypes(Type);
            tbType.BuildTree(treeWhDocTypes, false);
            DocumentType type = Find(Type, treeWhDocTypes);
            tbType.InitialNode = new TreeWhDocType() { Id = type.Id, Name = type.Name };    // Текущее значение типа документа

            tbType.DropDownWidth = 350;

            // Фильтрация по складам
            PlaceTo = new Place() { Id = -1 }; // Ограничение для складов (должно быть пусто)

            List<TreePlace> itemsTo  = await _presenter.GetPlace(PlaceTo);
            itemsTo.Insert(0, new TreePlace() { Name = "Отгрузка во вне", Id = -1, ParentId = 0 });
            tbPlaceTo.BuildTree(itemsTo, false); // Для отгрузки во вне корень в дереве не нужен
            TreePlace treeItemTo = new TreePlace() { Id = -1, Name = "Отгрузка во вне" }; // Текущее значение
            tbPlaceTo.InitialNode = treeItemTo;

            PlaceFrom = new Place() { Id = 4 }; // Ограничение по складу "А. Каххара, 19/21 (Полиграфия)"
            List<TreePlace> itemsFrom = await _presenter.GetPlace(PlaceFrom);
            tbPlaceFrom.BuildTree(itemsFrom); // Для фильтра по реальным местам хранения корень нужен
            TreePlace treeItemFrom = new TreePlace() { Id = 4, ParentId = 3, Name = "А. Каххара, 19/21 (Полиграфия)" }; // Текущее значение
            tbPlaceFrom.InitialNode = treeItemFrom;

            _presenter.LoadWhDocuments();
            gridStockOperation.DataSource = Documents;

        }

        #region Создание и редактирование документов

        public WhDocument? CurrentDocument
        {
            get
            {
                int row = gridStockOperation.Row;
                if (row < gridStockOperation.Rows.Fixed || row >= gridStockOperation.Rows.Count) return null;
                return gridStockOperation.Rows[row].DataSource as WhDocument;
            }
        }

        /// <summary>Список типов под кнопкой «Новый»; выбранный тип передаётся в chosen.</summary>
        public void ChooseDocumentType(IList<DocumentType> types, Action<DocumentType> chosen)
        {
            var menu = new ContextMenuStrip();
            foreach (DocumentType type in types)
            {
                DocumentType item = type;
                menu.Items.Add(new ToolStripMenuItem(item.Name, null, (s, e) => chosen(item)));
            }
            menu.Closed += (s, e) => menu.BeginInvoke(menu.Dispose);

            Rectangle bounds = NewToolStripButton.Bounds;
            menu.Show(toolStrip1, new Point(bounds.Left, bounds.Bottom));
        }

        public WhDocument? EditDocument(WhDocument document, bool isNew)
        {
            Form form;
            try
            {
                form = WhDocumentFormFactory.Create(document.Type);
            }
            catch (InvalidOperationException ex)
            {
                ShowMessage(ex.Message, "Форма документа");
                return null;
            }

            using (form)
            {
                var view = (IWhDocumentView)form;
                view.IsNew = isNew;
                view.Document = document.Clone();      // правим копию: отмена ничего не меняет
                if (isNew) form.Text += " (новый)";

                return form.ShowDialog(this) == DialogResult.OK ? view.Document : null;
            }
        }

        public void ShowMessage(string text, string caption = "") => MessageBox.Show(this, text, caption);

        private void gridStockOperation_DoubleClick(object? sender, EventArgs e)
        {
            HitTestInfo hit = gridStockOperation.HitTest(gridStockOperation.PointToClient(Control.MousePosition));
            if (hit.Row < gridStockOperation.Rows.Fixed) return;
            if (CurrentDocument == null) return;

            EditRequested?.Invoke(this, EventArgs.Empty);
        }

        #endregion

        public DocumentType Find(DocumentType type, List<TreeWhDocType> types)
        {
            foreach (TreeWhDocType t in types)
                if (t.DocumentType.Code == type.Code) return t.DocumentType;
            return null;
        }
    }
}
