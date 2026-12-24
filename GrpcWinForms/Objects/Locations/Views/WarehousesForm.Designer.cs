namespace GrpcWinForms.Objects.Locations.Views
{
    partial class WarehousesForm
    {
        /// <summary>
        /// Required designer variable.
        /// </summary>
        private System.ComponentModel.IContainer components = null;

        /// <summary>
        /// Clean up any resources being used.
        /// </summary>
        /// <param name="disposing">true if managed resources should be disposed; otherwise, false.</param>
        protected override void Dispose(bool disposing)
        {
            if (disposing && (components != null))
            {
                components.Dispose();
            }
            base.Dispose(disposing);
        }

        #region Windows Form Designer generated code

        /// <summary>
        /// Required method for Designer support - do not modify
        /// the contents of this method with the code editor.
        /// </summary>
        private void InitializeComponent()
        {
            components = new System.ComponentModel.Container();
            System.ComponentModel.ComponentResourceManager resources = new System.ComponentModel.ComponentResourceManager(typeof(WarehousesForm));
            C1.Win.FlexGrid.FooterDescription footerDescription1 = new C1.Win.FlexGrid.FooterDescription();
            C1.Win.FlexGrid.AggregateDefinition aggregateDefinition1 = new C1.Win.FlexGrid.AggregateDefinition();
            C1.Win.FlexGrid.FooterDescription footerDescription2 = new C1.Win.FlexGrid.FooterDescription();
            C1.Win.FlexGrid.AggregateDefinition aggregateDefinition2 = new C1.Win.FlexGrid.AggregateDefinition();
            panelTop = new Panel();
            txtSearch = new TextBox();
            lSearch = new Label();
            splitMain = new SplitContainer();
            gridWarehouses = new SmartLib.SmartGrid(components);
            tsWarehouses = new ToolStrip();
            btnWhNew = new ToolStripButton();
            btnWhEdit = new ToolStripButton();
            btnWhDelete = new ToolStripButton();
            btnWhMerge = new ToolStripButton();
            btnWhRefresh = new ToolStripButton();
            tsWhSeparator = new ToolStripSeparator();
            btnWhLevels = new ToolStripSplitButton();
            gridPlaces = new SmartLib.SmartGrid(components);
            tsPlaces = new ToolStrip();
            btnPlNew = new ToolStripButton();
            btnPlEdit = new ToolStripButton();
            btnPlDelete = new ToolStripButton();
            btnPlMove = new ToolStripButton();
            btnPlMerge = new ToolStripButton();
            btnPlRefresh = new ToolStripButton();
            tsPlSeparator = new ToolStripSeparator();
            btnPlLevels = new ToolStripSplitButton();
            lPlSearch = new ToolStripLabel();
            txtPlSearch = new ToolStripTextBox();
            panelTop.SuspendLayout();
            ((System.ComponentModel.ISupportInitialize)splitMain).BeginInit();
            splitMain.Panel1.SuspendLayout();
            splitMain.Panel2.SuspendLayout();
            splitMain.SuspendLayout();
            ((System.ComponentModel.ISupportInitialize)gridWarehouses).BeginInit();
            tsWarehouses.SuspendLayout();
            ((System.ComponentModel.ISupportInitialize)gridPlaces).BeginInit();
            tsPlaces.SuspendLayout();
            SuspendLayout();
            // 
            // panelTop
            // 
            panelTop.Controls.Add(txtSearch);
            panelTop.Controls.Add(lSearch);
            panelTop.Dock = DockStyle.Top;
            panelTop.Location = new Point(0, 0);
            panelTop.Name = "panelTop";
            panelTop.Size = new Size(1000, 34);
            panelTop.TabIndex = 0;
            // 
            // txtSearch
            // 
            txtSearch.Location = new Point(110, 5);
            txtSearch.Name = "txtSearch";
            txtSearch.PlaceholderText = "Enter — найти";
            txtSearch.Size = new Size(200, 23);
            txtSearch.TabIndex = 1;
            // 
            // lSearch
            // 
            lSearch.AutoSize = true;
            lSearch.Location = new Point(12, 8);
            lSearch.Name = "lSearch";
            lSearch.Size = new Size(85, 15);
            lSearch.TabIndex = 0;
            lSearch.Text = "Поиск склада:";
            // 
            // splitMain
            // 
            splitMain.Dock = DockStyle.Fill;
            splitMain.Location = new Point(0, 34);
            splitMain.Name = "splitMain";
            // 
            // splitMain.Panel1
            // 
            splitMain.Panel1.Controls.Add(gridWarehouses);
            splitMain.Panel1.Controls.Add(tsWarehouses);
            // 
            // splitMain.Panel2
            // 
            splitMain.Panel2.Controls.Add(gridPlaces);
            splitMain.Panel2.Controls.Add(tsPlaces);
            splitMain.Size = new Size(1000, 516);
            splitMain.SplitterDistance = 439;
            splitMain.SplitterWidth = 3;
            splitMain.TabIndex = 1;
            // 
            // gridWarehouses
            // 
            gridWarehouses.AllowEditing = false;
            gridWarehouses.AllowMerging = C1.Win.FlexGrid.AllowMergingEnum.FixedOnly;
            gridWarehouses.AllowMergingFixed = C1.Win.FlexGrid.AllowMergingEnum.FixedOnly;
            gridWarehouses.AllowNodeMove = false;
            gridWarehouses.AutoGenerateColumns = false;
            gridWarehouses.ColumnInfo = resources.GetString("gridWarehouses.ColumnInfo");
            gridWarehouses.Dock = DockStyle.Fill;
            gridWarehouses.DrawMode = C1.Win.FlexGrid.DrawModeEnum.OwnerDraw;
            aggregateDefinition1.Aggregate = C1.Win.FlexGrid.AggregateEnum.Count;
            aggregateDefinition1.Caption = "Всего: ";
            aggregateDefinition1.Column = 1;
            footerDescription1.Aggregates.Add(aggregateDefinition1);
            gridWarehouses.Footers.Descriptions.Add(footerDescription1);
            gridWarehouses.Footers.Fixed = true;
            gridWarehouses.IdName = null;
            gridWarehouses.Location = new Point(0, 31);
            gridWarehouses.Name = "gridWarehouses";
            gridWarehouses.Rows.Count = 2;
            gridWarehouses.SelectedRows = (List<int>)resources.GetObject("gridWarehouses.SelectedRows");
            gridWarehouses.SelectionMode = C1.Win.FlexGrid.SelectionModeEnum.Row;
            gridWarehouses.Size = new Size(439, 485);
            gridWarehouses.SortingType = SmartLib.SortingType.Descending;
            gridWarehouses.StyleInfo = resources.GetString("gridWarehouses.StyleInfo");
            gridWarehouses.TabIndex = 1;
            // 
            // tsWarehouses
            // 
            tsWarehouses.ImageScalingSize = new Size(24, 24);
            tsWarehouses.Items.AddRange(new ToolStripItem[] { btnWhNew, btnWhEdit, btnWhDelete, btnWhMerge, btnWhRefresh, tsWhSeparator, btnWhLevels });
            tsWarehouses.Location = new Point(0, 0);
            tsWarehouses.Name = "tsWarehouses";
            tsWarehouses.Size = new Size(439, 31);
            tsWarehouses.TabIndex = 0;
            // 
            // btnWhNew
            // 
            btnWhNew.DisplayStyle = ToolStripItemDisplayStyle.Image;
            btnWhNew.Image = Properties.Resources.icons8_документ_50;
            btnWhNew.ImageTransparentColor = Color.Magenta;
            btnWhNew.Name = "btnWhNew";
            btnWhNew.Size = new Size(28, 28);
            btnWhNew.Text = "Добавить склад в текущий город";
            // 
            // btnWhEdit
            // 
            btnWhEdit.DisplayStyle = ToolStripItemDisplayStyle.Image;
            btnWhEdit.Image = Properties.Resources.icons8_редактирование_файла_50;
            btnWhEdit.ImageTransparentColor = Color.Magenta;
            btnWhEdit.Name = "btnWhEdit";
            btnWhEdit.Size = new Size(28, 28);
            btnWhEdit.Text = "Изменить склад";
            // 
            // btnWhDelete
            // 
            btnWhDelete.DisplayStyle = ToolStripItemDisplayStyle.Image;
            btnWhDelete.Image = Properties.Resources.icons8_удалить_файл_50;
            btnWhDelete.ImageTransparentColor = Color.Magenta;
            btnWhDelete.Name = "btnWhDelete";
            btnWhDelete.Size = new Size(28, 28);
            btnWhDelete.Text = "Удалить склад";
            // 
            // btnWhMerge
            // 
            btnWhMerge.DisplayStyle = ToolStripItemDisplayStyle.Text;
            btnWhMerge.Name = "btnWhMerge";
            btnWhMerge.Size = new Size(78, 28);
            btnWhMerge.Text = "Объединить";
            btnWhMerge.ToolTipText = "Объединить помеченные склады в один (необратимо)";
            // 
            // btnWhRefresh
            // 
            btnWhRefresh.Alignment = ToolStripItemAlignment.Right;
            btnWhRefresh.Image = Properties.Resources.icons8_refresh_50;
            btnWhRefresh.ImageTransparentColor = Color.Magenta;
            btnWhRefresh.Name = "btnWhRefresh";
            btnWhRefresh.Size = new Size(89, 28);
            btnWhRefresh.Text = "Обновить";
            // 
            // tsWhSeparator
            // 
            tsWhSeparator.Name = "tsWhSeparator";
            tsWhSeparator.Size = new Size(6, 31);
            // 
            // btnWhLevels
            // 
            btnWhLevels.DisplayStyle = ToolStripItemDisplayStyle.Image;
            btnWhLevels.Image = Properties.Resources.icons8_дерево_папок_40;
            btnWhLevels.ImageTransparentColor = Color.Magenta;
            btnWhLevels.Name = "btnWhLevels";
            btnWhLevels.Size = new Size(40, 28);
            btnWhLevels.Text = "Уровень группировок";
            // 
            // gridPlaces
            // 
            gridPlaces.AllowEditing = false;
            gridPlaces.AllowMerging = C1.Win.FlexGrid.AllowMergingEnum.FixedOnly;
            gridPlaces.AllowMergingFixed = C1.Win.FlexGrid.AllowMergingEnum.FixedOnly;
            gridPlaces.AllowNodeMove = false;
            gridPlaces.AutoGenerateColumns = false;
            gridPlaces.ColumnInfo = resources.GetString("gridPlaces.ColumnInfo");
            gridPlaces.Dock = DockStyle.Fill;
            gridPlaces.DrawMode = C1.Win.FlexGrid.DrawModeEnum.OwnerDraw;
            aggregateDefinition2.Aggregate = C1.Win.FlexGrid.AggregateEnum.Count;
            aggregateDefinition2.Caption = "Всего: ";
            aggregateDefinition2.Column = 1;
            footerDescription2.Aggregates.Add(aggregateDefinition2);
            gridPlaces.Footers.Descriptions.Add(footerDescription2);
            gridPlaces.Footers.Fixed = true;
            gridPlaces.IdName = null;
            gridPlaces.Location = new Point(0, 31);
            gridPlaces.Name = "gridPlaces";
            gridPlaces.Rows.Count = 2;
            gridPlaces.SelectedRows = (List<int>)resources.GetObject("gridPlaces.SelectedRows");
            gridPlaces.SelectionMode = C1.Win.FlexGrid.SelectionModeEnum.Row;
            gridPlaces.Size = new Size(558, 485);
            gridPlaces.SortingType = SmartLib.SortingType.Descending;
            gridPlaces.StyleInfo = resources.GetString("gridPlaces.StyleInfo");
            gridPlaces.TabIndex = 1;
            // 
            // tsPlaces
            // 
            tsPlaces.ImageScalingSize = new Size(24, 24);
            tsPlaces.Items.AddRange(new ToolStripItem[] { btnPlNew, btnPlEdit, btnPlDelete, btnPlMove, btnPlMerge, btnPlRefresh, tsPlSeparator, btnPlLevels, lPlSearch, txtPlSearch });
            tsPlaces.Location = new Point(0, 0);
            tsPlaces.Name = "tsPlaces";
            tsPlaces.Size = new Size(558, 31);
            tsPlaces.TabIndex = 0;
            // 
            // btnPlNew
            // 
            btnPlNew.DisplayStyle = ToolStripItemDisplayStyle.Image;
            btnPlNew.Image = Properties.Resources.icons8_документ_50;
            btnPlNew.ImageTransparentColor = Color.Magenta;
            btnPlNew.Name = "btnPlNew";
            btnPlNew.Size = new Size(28, 28);
            btnPlNew.Text = "Добавить место в текущую строку (склад или место)";
            // 
            // btnPlEdit
            // 
            btnPlEdit.DisplayStyle = ToolStripItemDisplayStyle.Image;
            btnPlEdit.Image = Properties.Resources.icons8_редактирование_файла_50;
            btnPlEdit.ImageTransparentColor = Color.Magenta;
            btnPlEdit.Name = "btnPlEdit";
            btnPlEdit.Size = new Size(28, 28);
            btnPlEdit.Text = "Изменить место";
            // 
            // btnPlDelete
            // 
            btnPlDelete.DisplayStyle = ToolStripItemDisplayStyle.Image;
            btnPlDelete.Image = Properties.Resources.icons8_удалить_файл_50;
            btnPlDelete.ImageTransparentColor = Color.Magenta;
            btnPlDelete.Name = "btnPlDelete";
            btnPlDelete.Size = new Size(28, 28);
            btnPlDelete.Text = "Удалить место вместе с вложенными";
            // 
            // btnPlMove
            // 
            btnPlMove.DisplayStyle = ToolStripItemDisplayStyle.Text;
            btnPlMove.Name = "btnPlMove";
            btnPlMove.Size = new Size(70, 28);
            btnPlMove.Text = "Перенести";
            btnPlMove.ToolTipText = "Перенести помеченные места (или текущее) в другое место этого склада";
            // 
            // btnPlMerge
            // 
            btnPlMerge.DisplayStyle = ToolStripItemDisplayStyle.Text;
            btnPlMerge.Name = "btnPlMerge";
            btnPlMerge.Size = new Size(78, 28);
            btnPlMerge.Text = "Объединить";
            btnPlMerge.ToolTipText = "Объединить помеченные места в одно (необратимо)";
            // 
            // btnPlRefresh
            // 
            btnPlRefresh.Alignment = ToolStripItemAlignment.Right;
            btnPlRefresh.Image = Properties.Resources.icons8_refresh_50;
            btnPlRefresh.ImageTransparentColor = Color.Magenta;
            btnPlRefresh.Name = "btnPlRefresh";
            btnPlRefresh.Size = new Size(89, 28);
            btnPlRefresh.Text = "Обновить";
            // 
            // tsPlSeparator
            // 
            tsPlSeparator.Name = "tsPlSeparator";
            tsPlSeparator.Size = new Size(6, 31);
            // 
            // btnPlLevels
            // 
            btnPlLevels.DisplayStyle = ToolStripItemDisplayStyle.Image;
            btnPlLevels.Image = Properties.Resources.icons8_дерево_папок_40;
            btnPlLevels.ImageTransparentColor = Color.Magenta;
            btnPlLevels.Name = "btnPlLevels";
            btnPlLevels.Size = new Size(40, 28);
            btnPlLevels.Text = "Уровень группировок";
            // 
            // lPlSearch
            // 
            lPlSearch.Name = "lPlSearch";
            lPlSearch.Size = new Size(45, 28);
            lPlSearch.Text = "Поиск:";
            // 
            // txtPlSearch
            // 
            txtPlSearch.Name = "txtPlSearch";
            txtPlSearch.Size = new Size(140, 31);
            txtPlSearch.ToolTipText = "Enter — найти место";
            // 
            // WarehousesForm
            // 
            AutoScaleDimensions = new SizeF(7F, 15F);
            AutoScaleMode = AutoScaleMode.Font;
            ClientSize = new Size(1000, 550);
            Controls.Add(splitMain);
            Controls.Add(panelTop);
            Name = "WarehousesForm";
            Text = "Склады и места хранения";
            panelTop.ResumeLayout(false);
            panelTop.PerformLayout();
            splitMain.Panel1.ResumeLayout(false);
            splitMain.Panel1.PerformLayout();
            splitMain.Panel2.ResumeLayout(false);
            splitMain.Panel2.PerformLayout();
            ((System.ComponentModel.ISupportInitialize)splitMain).EndInit();
            splitMain.ResumeLayout(false);
            ((System.ComponentModel.ISupportInitialize)gridWarehouses).EndInit();
            tsWarehouses.ResumeLayout(false);
            tsWarehouses.PerformLayout();
            ((System.ComponentModel.ISupportInitialize)gridPlaces).EndInit();
            tsPlaces.ResumeLayout(false);
            tsPlaces.PerformLayout();
            ResumeLayout(false);
        }

        #endregion

        private Panel panelTop;
        private TextBox txtSearch;
        private Label lSearch;
        private SplitContainer splitMain;
        private SmartLib.SmartGrid gridWarehouses;
        private ToolStrip tsWarehouses;
        private ToolStripButton btnWhNew;
        private ToolStripButton btnWhEdit;
        private ToolStripButton btnWhDelete;
        private ToolStripButton btnWhMerge;
        private ToolStripButton btnWhRefresh;
        private ToolStripSeparator tsWhSeparator;
        private ToolStripSplitButton btnWhLevels;
        private SmartLib.SmartGrid gridPlaces;
        private ToolStrip tsPlaces;
        private ToolStripButton btnPlNew;
        private ToolStripButton btnPlEdit;
        private ToolStripButton btnPlDelete;
        private ToolStripButton btnPlMove;
        private ToolStripButton btnPlMerge;
        private ToolStripButton btnPlRefresh;
        private ToolStripSeparator tsPlSeparator;
        private ToolStripSplitButton btnPlLevels;
        private ToolStripLabel lPlSearch;
        private ToolStripTextBox txtPlSearch;
    }
}
