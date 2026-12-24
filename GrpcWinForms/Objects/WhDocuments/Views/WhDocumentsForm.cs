using C1.Win.FlexGrid;
using C1.Win.TreeView;
using GrpcCommonNet.Library.Common;
using GrpcWinForms.Controls.TreeBox;
using GrpcWinForms.Objects.DocumentTypes.Models;
using GrpcWinForms.Objects.WhDocuments.Models;
using GrpcWinForms.Objects.WhDocuments.Presenters;
using GrpcWinForms.Objects.WhDocuments.WhDocumentView;
using GrpcWinForms.Objects.Statuses.Sources;
using GrpcWinForms.Objects.Statuses.Views;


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
using GrpcWinForms.Models;

namespace GrpcWinForms.Objects.WhDocuments.Views
{
    public partial class WhDocumentsForm : Form, IWhDocuments
    {
        private WhDocumentsPresenter _presenter;


        #region Общие Свойства интерфейса
        public bool DialogMode { get; set; }
        private BindingList<WhDocumentRow> _documents = new();

        /// <summary>Строки списка; при замене списка грид перепривязывается.</summary>
        public BindingList<WhDocumentRow> Documents
        {
            get => _documents;
            set
            {
                _documents = value ?? new BindingList<WhDocumentRow>();
                gridStockOperation.DataSource = _documents;
                CurrentDocumentChanged?.Invoke(this, EventArgs.Empty);
            }
        }

        /// <summary>Строки текущего документа в нижней панели.</summary>
        public BindingList<WhDocumentLineRow> Lines
        {
            set => smartGrid1.DataSource = value ?? new BindingList<WhDocumentLineRow>();
        }

        #endregion

        #region Фильтры

        /// <summary>Ветка типов, для которой открыт список (задаётся из меню).</summary>
        public DocumentType Type { get; set; }

        /// <summary>Ограничения деревьев мест в фильтрах (0 — все места).</summary>
        public Location PlaceTo { get; set; }
        public Location PlaceFrom { get; set; }

        public PeriodBox Period => periodBox;

        public DocumentType? FilterType => SelectedOrInitial(tbType) is TreeWhDocType t ? t.DocumentType : null;
        public int FilterContragentFromId => cddContragentFrom.SelectedItem?.Id ?? 0;
        public int FilterContragentToId => cddContragentTo.SelectedItem?.Id ?? 0;
        public int FilterLocationFromId => SelectedPlaceId(tbPlaceFrom);
        public int FilterLocationToId => SelectedPlaceId(tbPlaceTo);
        public string FilterNumber => c1TextBox1.Text?.Trim() ?? string.Empty;

        /// <summary>Id выбранного места; корень «...» (0) и «Во вне» (-1) — без отбора.</summary>
        private static int SelectedPlaceId(TreeBox box)
        {
            int id = SelectedOrInitial(box)?.Id ?? 0;
            return id > 0 ? id : 0;
        }

        /// <summary>Выбранный узел, иначе начальный; null — дерево ещё не построено или ничего не выбрано.</summary>
        private static ITreeBoxData? SelectedOrInitial(TreeBox box)
        {
            try
            {
                return box.SelectedNode ?? box.InitialNode;
            }
            catch (Exception)
            {
                return null;     // начальный узел не задан
            }
        }

        #endregion

        public event EventHandler? CreateRequested;
        public event EventHandler? EditRequested;
        public event EventHandler? DeleteRequested;
        public event EventHandler? RefreshRequested;
        public event EventHandler? StatusesRequested;
        public event EventHandler? CurrentDocumentChanged;

        public WhDocumentsForm()
        {
            InitializeComponent();
            if (LicenseManager.UsageMode == LicenseUsageMode.Designtime) return;
            _presenter = new WhDocumentsPresenter(this);
            Setup();

            NewToolStripButton.Click += (s, e) => CreateRequested?.Invoke(this, EventArgs.Empty);
            EditToolStripButton.Click += (s, e) => EditRequested?.Invoke(this, EventArgs.Empty);
            DeleteToolStripButton.Click += (s, e) => DeleteRequested?.Invoke(this, EventArgs.Empty);
            RefreshToolStripButton.Click += (s, e) => RefreshRequested?.Invoke(this, EventArgs.Empty);
            StatusesToolStripButton.Click += (s, e) => StatusesRequested?.Invoke(this, EventArgs.Empty);
            gridStockOperation.DoubleClick += gridStockOperation_DoubleClick;
            FormClosed += (s, e) => _presenter.Dispose();       // отписка от событий документов
        }

        private void Setup()
        {
            if (LicenseManager.UsageMode == LicenseUsageMode.Designtime) return;

            periodBox.Period.SetPeriod(DateTime.Now.AddDays(-90), DateTime.Now);

            cddContragentFrom.GetDataSourceFuncAsync = WhDocumentView.Repositories.WhDocumentRepository.LoadCompany;
            cddContragentTo.GetDataSourceFuncAsync = WhDocumentView.Repositories.WhDocumentRepository.LoadCompany;

            // Колонки грида привязываются к свойствам WhDocumentRow по имени
            string[] names = { "", "Id", "Status", "Number", "Date", "Type",
                               "ContragentFrom", "LocationFrom", "ContragentTo", "LocationTo", "Income", "Outcome" };
            for (int c = 1; c < names.Length && c < gridStockOperation.Cols.Count; c++)
                gridStockOperation.Cols[c].Name = names[c];

            // Строки документа (нижняя панель): колонки привязываются к свойствам WhDocumentLineRow
            string[] lineNames = { "", "Name", "Ikpu", "Unit", "Quantity", "Price", "Amount", "VatPrc", "SumVat", "Sum" };
            for (int c = 1; c < lineNames.Length && c < smartGrid1.Cols.Count; c++)
                smartGrid1.Cols[c].Name = lineNames[c];
            smartGrid1.AllowEditing = false;

            gridStockOperation.AfterRowColChange += (s, e) =>
            {
                if (e.OldRange.r1 != e.NewRange.r1) CurrentDocumentChanged?.Invoke(this, EventArgs.Empty);
            };

            // Подсказка к колонке «Статус» — полное наименование статуса (в ячейке только краткое).
            // SmartGrid ставит подсказку с содержимым ячейки раньше (его обработчик подписан первым) — здесь она заменяется.
            gridStockOperation.MouseEnterCell += (s, e) =>
            {
                if (e.Row < gridStockOperation.Rows.Fixed || e.Row >= gridStockOperation.Rows.Count) return;
                if (e.Col < 0 || gridStockOperation.Cols[e.Col].Name != "Status") return;
                if (gridStockOperation.Rows[e.Row].DataSource is not WhDocumentRow row) return;
                gridStockOperation.ToolTip.SetToolTip(gridStockOperation, string.IsNullOrEmpty(row.StatusName) ? null : row.StatusName);
            };
        }

        private async void WhDocumentsForm_Load(object sender, EventArgs e)
        {
            Utils.SetBusy(true, this);
            try
            {
                // Фильтрация по типу документа
                if (Type == null) Type = new DocumentType() { Code = "WhDocuments" };
                List<TreeWhDocType> treeWhDocTypes = await _presenter.GetChildsWhDocTypes(Type);
                tbType.BuildTree(treeWhDocTypes, false);
                DocumentType type = Find(Type, treeWhDocTypes);
                tbType.InitialNode = new TreeWhDocType() { Id = type.Id, Name = type.Name };    // Текущее значение типа документа

                tbType.DropDownWidth = 350;

                // Фильтрация по складам
                PlaceTo = new Location() { Id = 0 }; // Ограничение для складов (должно быть пусто)

                List<TreePlace> itemsTo  = await _presenter.GetPlace(PlaceTo);
                //itemsTo.Insert(0, new TreePlace() { Name = "Во вне", Id = -1, ParentId = 0 });
                tbPlaceTo.BuildTree(itemsTo, false); // Для отгрузки во вне корень в дереве не нужен
                //TreePlace treeItemTo = new TreePlace() { Id = -1, Name = "Во вне" }; // Текущее значение
                //tbPlaceTo.InitialNode = treeItemTo;

                PlaceFrom = new Location() { Id = 0 }; // Ограничение по складу "А. Каххара, 19/21 (Полиграфия)"
                List<TreePlace> itemsFrom = await _presenter.GetPlace(PlaceFrom);
                tbPlaceFrom.BuildTree(itemsFrom); // Для фильтра по реальным местам хранения корень нужен
                //TreePlace treeItemFrom = new TreePlace() { Id = 338, ParentId = -1 }; // Текущее значение
                //tbPlaceFrom.InitialNode = treeItemFrom;

            }
            finally
            {
                Utils.SetBusy(false, this);
            }

            _presenter.LoadWhDocuments();
        }

        #region Создание и редактирование документов

        public WhDocument? CurrentDocument => CurrentRow?.Document;

        public WhDocumentRow? CurrentRow
        {
            get
            {
                int row = gridStockOperation.Row;
                if (row < gridStockOperation.Rows.Fixed || row >= gridStockOperation.Rows.Count) return null;
                return gridStockOperation.Rows[row].DataSource as WhDocumentRow;
            }
        }

        public bool MoveCurrentFrom(ICollection<WhDocumentRow> rows)
        {
            WhDocumentRow? current = CurrentRow;
            if (current == null || !rows.Contains(current)) return true;

            int fixedRows = gridStockOperation.Rows.Fixed;
            int count = gridStockOperation.Rows.Count;
            int start = gridStockOperation.Row;

            // Следующая строка данных не из rows, иначе предыдущая (строки футеров без DataSource пропускаются)
            for (int r = start + 1; r < count; r++)
                if (gridStockOperation.Rows[r].DataSource is WhDocumentRow next && !rows.Contains(next))
                {
                    gridStockOperation.Row = r;
                    return true;
                }
            for (int r = start - 1; r >= fixedRows; r--)
                if (gridStockOperation.Rows[r].DataSource is WhDocumentRow previous && !rows.Contains(previous))
                {
                    gridStockOperation.Row = r;
                    return true;
                }
            return false;
        }

        public IList<WhDocument> MarkedDocuments
        {
            get
            {
                var result = new List<WhDocument>();
                if (gridStockOperation.SelectedRows == null) return result;
                foreach (int row in gridStockOperation.SelectedRows)
                {
                    if (row < gridStockOperation.Rows.Fixed || row >= gridStockOperation.Rows.Count) continue;
                    if (gridStockOperation.Rows[row].DataSource is WhDocumentRow r) result.Add(r.Document);
                }
                return result;
            }
        }

        public void ClearMarks()
        {
            gridStockOperation.SelectedRows?.Clear();
            gridStockOperation.Invalidate();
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

        public void OpenDocument(WhDocument document, bool isNew)
        {
            // Документ уже открыт — активируем его форму
            if (!isNew && document.Id > 0)
            {
                FormCollection forms = System.Windows.Forms.Application.OpenForms;
                Form? opened = null;
                foreach (var f in forms)
                    if (f is IWhDocumentView v && !v.IsNew && v.Document?.Id == document.Id
                        && (v.Document.View?.Id ?? 0) == (document.View?.Id ?? 0))   // заявка и ордер — разные формы
                    {
                        opened = (Form)f; break;
                    }

                if (opened != null)
                {
                    opened.Activate();
                    return;
                }
            }

            Form form;
            try
            {
                // Ордер-представление открывается своей формой
                form = WhDocumentFormFactory.Create(document.View ?? document.Type);
            }
            catch (InvalidOperationException ex)
            {
                ShowMessage(ex.Message, "Форма документа");
                return;
            }

            var view = (IWhDocumentView)form;
            view.IsNew = isNew;
            view.Document = document.Clone();      // форма правит копию: отмена ничего не меняет
            if (isNew) form.Text += " (новый)";

            if (MdiParent != null)
            {
                form.MdiParent = MdiParent;
                form.Show();
            }
            else
            {
                form.Show(this);
            }
        }

        public bool EditStatuses(WhDocument document) =>
            SetStatusForm.Edit(this, new WhDocumentStatusSource(document, document.View?.Id ?? 0));

        public void RunOnUiThread(Action action)
        {
            if (IsDisposed) return;
            if (InvokeRequired) BeginInvoke(action);
            else action();
        }

        public void ShowMessage(string text, string caption = "") => MessageBox.Show(this, text, caption);

        public void SetDirectionColumns(bool showIncome, bool showOutcome)
        {
            int income = gridStockOperation.Cols.IndexOf("Income");
            int outcome = gridStockOperation.Cols.IndexOf("Outcome");
            if (income >= 0) gridStockOperation.Cols[income].Visible = showIncome;
            if (outcome >= 0) gridStockOperation.Cols[outcome].Visible = showOutcome;
        }

        public bool Confirm(string text, string caption = "") =>
            MessageBox.Show(this, text, caption, MessageBoxButtons.YesNo, MessageBoxIcon.Question) == DialogResult.Yes;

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
