namespace GrpcWinForms.Objects.WhStock.Views
{
    partial class WhStockForm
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
            System.ComponentModel.ComponentResourceManager resources = new System.ComponentModel.ComponentResourceManager(typeof(WhStockForm));
            C1.Win.FlexGrid.FooterDescription footerDescription1 = new C1.Win.FlexGrid.FooterDescription();
            C1.Win.FlexGrid.AggregateDefinition aggregateDefinition1 = new C1.Win.FlexGrid.AggregateDefinition();
            C1.Win.FlexGrid.FooterDescription footerDescription2 = new C1.Win.FlexGrid.FooterDescription();
            C1.Win.FlexGrid.AggregateDefinition aggregateDefinition2 = new C1.Win.FlexGrid.AggregateDefinition();
            SmartLib.StringItem stringItem1 = new SmartLib.StringItem();
            SmartLib.StringItem stringItem2 = new SmartLib.StringItem();
            panel2 = new Panel();
            c1SplitContainer1 = new C1.Win.SplitContainer.C1SplitContainer();
            c1SplitterPanel1 = new C1.Win.SplitContainer.C1SplitterPanel();
            smartGrid1 = new SmartLib.SmartGrid(components);
            toolStrip1 = new ToolStrip();
            toolStripButtonRefresh = new ToolStripButton();
            toolStripButtonLevels = new ToolStripSplitButton();
            toolStripButtonPath = new ToolStripButton();
            c1SplitterPanel2 = new C1.Win.SplitContainer.C1SplitterPanel();
            operationsView = new WhStockOperationsControl();
            tsProduct = new ToolStrip();
            btnProductRefresh = new ToolStripButton();
            btnTreeStruct = new ToolStripButton();
            btnTransfer = new ToolStripButton();
            lblConfirmed = new ToolStripLabel();
            btnSelect = new ToolStripButton();
            panel1 = new Panel();
            checkOnlyPresent = new CheckBox();
            lName = new Label();
            txtName = new TextBox();
            lDate = new Label();
            periodBox = new SmartLib.PeriodBox(components);
            lPlace = new Label();
            tbPlace = new GrpcWinForms.Controls.TreeBox.TreeBox(components);
            c1SplitterPanel3 = new C1.Win.SplitContainer.C1SplitterPanel();
            gridProducts = new SmartLib.SmartGrid(components);
            panel2.SuspendLayout();
            ((System.ComponentModel.ISupportInitialize)c1SplitContainer1).BeginInit();
            c1SplitContainer1.SuspendLayout();
            c1SplitterPanel1.SuspendLayout();
            ((System.ComponentModel.ISupportInitialize)smartGrid1).BeginInit();
            toolStrip1.SuspendLayout();
            c1SplitterPanel2.SuspendLayout();
            tsProduct.SuspendLayout();
            panel1.SuspendLayout();
            ((System.ComponentModel.ISupportInitialize)periodBox).BeginInit();
            ((System.ComponentModel.ISupportInitialize)tbPlace).BeginInit();
            c1SplitterPanel3.SuspendLayout();
            ((System.ComponentModel.ISupportInitialize)gridProducts).BeginInit();
            SuspendLayout();
            // 
            // panel2
            // 
            panel2.Controls.Add(c1SplitContainer1);
            panel2.Dock = DockStyle.Fill;
            panel2.Location = new Point(0, 36);
            panel2.Name = "panel2";
            panel2.Size = new Size(1224, 487);
            panel2.TabIndex = 3;
            // 
            // c1SplitContainer1
            // 
            c1SplitContainer1.AutoSizeElement = C1.Framework.AutoSizeElement.Both;
            c1SplitContainer1.Dock = DockStyle.Fill;
            c1SplitContainer1.EnlargeCollapsingHandle = true;
            c1SplitContainer1.HeaderButtonBackColor = Color.Transparent;
            c1SplitContainer1.Location = new Point(0, 0);
            c1SplitContainer1.Name = "c1SplitContainer1";
            c1SplitContainer1.Panels.Add(c1SplitterPanel1);
            c1SplitContainer1.Panels.Add(c1SplitterPanel3);
            c1SplitContainer1.Panels.Add(c1SplitterPanel2);
            c1SplitContainer1.Size = new Size(1224, 487);
            c1SplitContainer1.SplitterWidth = 2;
            c1SplitContainer1.TabIndex = 3;
            // 
            // c1SplitterPanel1
            // 
            c1SplitterPanel1.Collapsible = true;
            c1SplitterPanel1.Controls.Add(smartGrid1);
            c1SplitterPanel1.Controls.Add(toolStrip1);
            c1SplitterPanel1.Dock = C1.Win.SplitContainer.PanelDockStyle.Left;
            c1SplitterPanel1.KeepRelativeSize = false;
            c1SplitterPanel1.Location = new Point(0, 0);
            c1SplitterPanel1.Name = "c1SplitterPanel1";
            c1SplitterPanel1.Size = new Size(315, 487);
            c1SplitterPanel1.SizeRatio = 30D;
            c1SplitterPanel1.TabIndex = 0;
            c1SplitterPanel1.Width = 326;
            // 
            // smartGrid1
            // 
            smartGrid1.AllowEditing = false;
            smartGrid1.AllowMerging = C1.Win.FlexGrid.AllowMergingEnum.FixedOnly;
            smartGrid1.AllowMergingFixed = C1.Win.FlexGrid.AllowMergingEnum.FixedOnly;
            smartGrid1.AllowNodeMove = false;
            smartGrid1.ColumnInfo = resources.GetString("smartGrid1.ColumnInfo");
            smartGrid1.Dock = DockStyle.Fill;
            smartGrid1.DrawMode = C1.Win.FlexGrid.DrawModeEnum.OwnerDraw;
            aggregateDefinition1.Aggregate = C1.Win.FlexGrid.AggregateEnum.Count;
            aggregateDefinition1.Caption = "Всего: ";
            aggregateDefinition1.Column = 2;
            footerDescription1.Aggregates.Add(aggregateDefinition1);
            smartGrid1.Footers.Descriptions.Add(footerDescription1);
            smartGrid1.Footers.Fixed = true;
            smartGrid1.IdName = null;
            smartGrid1.Location = new Point(0, 31);
            smartGrid1.Name = "smartGrid1";
            smartGrid1.Rows.Count = 51;
            smartGrid1.SelectedRows = (List<int>)resources.GetObject("smartGrid1.SelectedRows");
            smartGrid1.SelectionMode = C1.Win.FlexGrid.SelectionModeEnum.Row;
            smartGrid1.Size = new Size(315, 456);
            smartGrid1.SortingType = SmartLib.SortingType.Descending;
            smartGrid1.StyleInfo = resources.GetString("smartGrid1.StyleInfo");
            smartGrid1.TabIndex = 3;
            smartGrid1.Tree.Column = 2;
            // 
            // toolStrip1
            // 
            toolStrip1.ImageScalingSize = new Size(24, 24);
            toolStrip1.Items.AddRange(new ToolStripItem[] { toolStripButtonRefresh, toolStripButtonLevels, toolStripButtonPath });
            toolStrip1.Location = new Point(0, 0);
            toolStrip1.Name = "toolStrip1";
            toolStrip1.Size = new Size(315, 31);
            toolStrip1.TabIndex = 0;
            toolStrip1.Text = "toolStrip1";
            // 
            // toolStripButtonRefresh
            // 
            toolStripButtonRefresh.Alignment = ToolStripItemAlignment.Right;
            toolStripButtonRefresh.Image = Properties.Resources.icons8_refresh_50;
            toolStripButtonRefresh.ImageTransparentColor = Color.Magenta;
            toolStripButtonRefresh.Name = "toolStripButtonRefresh";
            toolStripButtonRefresh.Size = new Size(89, 28);
            toolStripButtonRefresh.Text = "Обновить";
            toolStripButtonRefresh.Click += toolStripButtonRefresh_Click;
            // 
            // toolStripButtonLevels
            // 
            toolStripButtonLevels.DisplayStyle = ToolStripItemDisplayStyle.Image;
            toolStripButtonLevels.Image = Properties.Resources.icons8_дерево_папок_40;
            toolStripButtonLevels.ImageTransparentColor = Color.Magenta;
            toolStripButtonLevels.Name = "toolStripButtonLevels";
            toolStripButtonLevels.Size = new Size(40, 28);
            toolStripButtonLevels.Text = "Уровень группировок";
            toolStripButtonLevels.ButtonClick += toolStripButtonLevels_ButtonClick;
            // 
            // toolStripButtonPath
            // 
            toolStripButtonPath.CheckOnClick = true;
            toolStripButtonPath.DisplayStyle = ToolStripItemDisplayStyle.Image;
            toolStripButtonPath.Image = Properties.Resources.icons8_древовидная_структура_50;
            toolStripButtonPath.ImageTransparentColor = Color.Magenta;
            toolStripButtonPath.Name = "toolStripButtonPath";
            toolStripButtonPath.Size = new Size(28, 28);
            toolStripButtonPath.Text = "Только текущая ветка";
            toolStripButtonPath.Click += toolStripButtonPath_Click;
            // 
            // c1SplitterPanel2
            // 
            c1SplitterPanel2.Collapsible = true;
            c1SplitterPanel2.Controls.Add(gridProducts);
            c1SplitterPanel2.Controls.Add(tsProduct);
            c1SplitterPanel2.Height = 340;
            c1SplitterPanel2.Location = new Point(328, 0);
            c1SplitterPanel2.Name = "c1SplitterPanel2";
            c1SplitterPanel2.Size = new Size(896, 329);
            c1SplitterPanel2.SizeRatio = 70D;
            c1SplitterPanel2.TabIndex = 1;
            c1SplitterPanel2.Width = 896;
            // 
            // operationsView
            // 
            operationsView.Dock = DockStyle.Fill;
            operationsView.Location = new Point(0, 0);
            operationsView.Name = "operationsView";
            operationsView.Size = new Size(896, 124);
            operationsView.TabIndex = 3;
            // 
            // tsProduct
            // 
            tsProduct.ImageScalingSize = new Size(24, 24);
            tsProduct.Items.AddRange(new ToolStripItem[] { btnProductRefresh, btnTreeStruct, btnTransfer, lblConfirmed, btnSelect });
            tsProduct.Location = new Point(0, 0);
            tsProduct.Name = "tsProduct";
            tsProduct.Size = new Size(896, 31);
            tsProduct.TabIndex = 1;
            tsProduct.Text = "toolStrip2";
            // 
            // btnProductRefresh
            // 
            btnProductRefresh.Alignment = ToolStripItemAlignment.Right;
            btnProductRefresh.Image = Properties.Resources.icons8_refresh_50;
            btnProductRefresh.ImageTransparentColor = Color.Magenta;
            btnProductRefresh.Name = "btnProductRefresh";
            btnProductRefresh.Size = new Size(89, 28);
            btnProductRefresh.Text = "Обновить";
            btnProductRefresh.Click += btnProductRefresh_Click;
            // 
            // btnTreeStruct
            // 
            btnTreeStruct.DisplayStyle = ToolStripItemDisplayStyle.Image;
            btnTreeStruct.Image = Properties.Resources.tree_structure_50x50_transparent;
            btnTreeStruct.ImageTransparentColor = Color.Magenta;
            btnTreeStruct.Name = "btnTreeStruct";
            btnTreeStruct.Size = new Size(28, 28);
            btnTreeStruct.Text = "Перейти к узлу товара";
            btnTreeStruct.Click += btnTreeStruct_Click;
            // 
            // btnTransfer
            // 
            btnTransfer.DisplayStyle = ToolStripItemDisplayStyle.Text;
            btnTransfer.Enabled = false;
            btnTransfer.Name = "btnTransfer";
            btnTransfer.Size = new Size(115, 28);
            btnTransfer.Text = "Перенести остатки";
            btnTransfer.ToolTipText = "Подтвердить остатки всех складов на новую дату";
            btnTransfer.Click += btnTransfer_Click;
            // 
            // lblConfirmed
            // 
            lblConfirmed.Name = "lblConfirmed";
            lblConfirmed.Size = new Size(0, 28);
            // 
            // btnSelect
            // 
            btnSelect.Alignment = ToolStripItemAlignment.Right;
            btnSelect.DisplayStyle = ToolStripItemDisplayStyle.Text;
            btnSelect.Name = "btnSelect";
            btnSelect.Size = new Size(58, 28);
            btnSelect.Text = "Выбрать";
            btnSelect.ToolTipText = "Добавить помеченные товары (нет пометок — текущий) в документ";
            btnSelect.Visible = false;
            btnSelect.Click += btnSelect_Click;
            // 
            // panel1
            // 
            panel1.Controls.Add(checkOnlyPresent);
            panel1.Controls.Add(lName);
            panel1.Controls.Add(txtName);
            panel1.Controls.Add(lDate);
            panel1.Controls.Add(periodBox);
            panel1.Controls.Add(lPlace);
            panel1.Controls.Add(tbPlace);
            panel1.Dock = DockStyle.Top;
            panel1.Location = new Point(0, 0);
            panel1.Name = "panel1";
            panel1.Size = new Size(1224, 36);
            panel1.TabIndex = 2;
            // 
            // checkOnlyPresent
            // 
            checkOnlyPresent.AutoSize = true;
            checkOnlyPresent.CheckAlign = ContentAlignment.MiddleRight;
            checkOnlyPresent.Checked = true;
            checkOnlyPresent.CheckState = CheckState.Checked;
            checkOnlyPresent.Location = new Point(866, 8);
            checkOnlyPresent.Name = "checkOnlyPresent";
            checkOnlyPresent.Size = new Size(128, 19);
            checkOnlyPresent.TabIndex = 6;
            checkOnlyPresent.Text = "Только с остатком";
            checkOnlyPresent.UseVisualStyleBackColor = true;
            // 
            // lName
            // 
            lName.AutoSize = true;
            lName.Location = new Point(546, 10);
            lName.Name = "lName";
            lName.Size = new Size(93, 15);
            lName.TabIndex = 4;
            lName.Text = "Наименование:";
            // 
            // txtName
            // 
            txtName.Location = new Point(645, 6);
            txtName.Name = "txtName";
            txtName.PlaceholderText = "Наименование краткое или полное";
            txtName.Size = new Size(202, 23);
            txtName.TabIndex = 5;
            // 
            // lDate
            // 
            lDate.AutoSize = true;
            lDate.Location = new Point(20, 10);
            lDate.Name = "lDate";
            lDate.Size = new Size(52, 15);
            lDate.TabIndex = 0;
            lDate.Text = "Период:";
            // 
            // periodBox
            // 
            periodBox.Location = new Point(78, 6);
            periodBox.Name = "periodBox";
            periodBox.Period.From = new DateTime(2026, 1, 1, 0, 0, 0, 0);
            periodBox.Period.To = new DateTime(2026, 12, 31, 23, 59, 59, 0);
            periodBox.TabIndex = 1;
            // 
            // lPlace
            // 
            lPlace.AutoSize = true;
            lPlace.Location = new Point(266, 10);
            lPlace.Name = "lPlace";
            lPlace.Size = new Size(43, 15);
            lPlace.TabIndex = 2;
            lPlace.Text = "Склад:";
            // 
            // tbPlace
            // 
            tbPlace.Location = new Point(316, 6);
            tbPlace.Name = "tbPlace";
            tbPlace.Placeholder = "Все склады";
            tbPlace.Size = new Size(210, 23);
            tbPlace.TabIndex = 3;
            tbPlace.Value = "";
            // 
            // c1SplitterPanel3
            // 
            c1SplitterPanel3.Collapsible = true;
            c1SplitterPanel3.Controls.Add(operationsView);
            c1SplitterPanel3.Dock = C1.Win.SplitContainer.PanelDockStyle.Bottom;
            c1SplitterPanel3.Height = 200;
            c1SplitterPanel3.Location = new Point(328, 363);
            c1SplitterPanel3.Name = "c1SplitterPanel3";
            c1SplitterPanel3.Size = new Size(896, 124);
            c1SplitterPanel3.TabIndex = 2;
            c1SplitterPanel3.Text = "Операции и бронь";
            // 
            // gridProducts
            // 
            gridProducts.AllowEditing = false;
            gridProducts.AllowMerging = C1.Win.FlexGrid.AllowMergingEnum.FixedOnly;
            gridProducts.AllowMergingFixed = C1.Win.FlexGrid.AllowMergingEnum.FixedOnly;
            gridProducts.AllowNodeMove = false;
            gridProducts.AutoGenerateColumns = false;
            gridProducts.ColumnInfo = resources.GetString("gridProducts.ColumnInfo");
            gridProducts.Dock = DockStyle.Fill;
            gridProducts.DrawMode = C1.Win.FlexGrid.DrawModeEnum.OwnerDraw;
            aggregateDefinition2.Aggregate = C1.Win.FlexGrid.AggregateEnum.Count;
            aggregateDefinition2.Caption = "Всего: ";
            aggregateDefinition2.Column = 1;
            footerDescription2.Aggregates.Add(aggregateDefinition2);
            gridProducts.Footers.Descriptions.Add(footerDescription2);
            gridProducts.Footers.Fixed = true;
            stringItem1.Name = "Head1";
            stringItem1.Value = "...;Краткое наименование;Вн. код;Артикул;Ед.изм.;Склад;Место;На начало периода;На начало периода;На начало периода;Обороты;Обороты;На конец периода;На конец периода;На конец периода;";
            stringItem2.Name = "Head2";
            stringItem2.Value = "...;Краткое наименование;Вн. код;Артикул;Ед.изм.;Склад;Место;Остаток;Бронь;Свободно;Приход;Расход;Остаток;Бронь;Свободно;";
            gridProducts.Headers.Add(stringItem1);
            gridProducts.Headers.Add(stringItem2);
            gridProducts.IdName = null;
            gridProducts.Location = new Point(0, 31);
            gridProducts.Name = "gridProducts";
            gridProducts.Rows.Count = 51;
            gridProducts.Rows.Fixed = 2;
            gridProducts.SelectedRows = (List<int>)resources.GetObject("gridProducts.SelectedRows");
            gridProducts.SelectionMode = C1.Win.FlexGrid.SelectionModeEnum.Row;
            gridProducts.Size = new Size(896, 298);
            gridProducts.SortingType = SmartLib.SortingType.Descending;
            gridProducts.StyleInfo = resources.GetString("gridProducts.StyleInfo");
            gridProducts.TabIndex = 0;
            // 
            // WhStockForm
            // 
            AutoScaleDimensions = new SizeF(7F, 15F);
            AutoScaleMode = AutoScaleMode.Font;
            ClientSize = new Size(1224, 523);
            Controls.Add(panel2);
            Controls.Add(panel1);
            Name = "WhStockForm";
            Text = "Остатки";
            Load += WhStockForm_Load;
            panel2.ResumeLayout(false);
            ((System.ComponentModel.ISupportInitialize)c1SplitContainer1).EndInit();
            c1SplitContainer1.ResumeLayout(false);
            c1SplitterPanel1.ResumeLayout(false);
            c1SplitterPanel1.PerformLayout();
            ((System.ComponentModel.ISupportInitialize)smartGrid1).EndInit();
            toolStrip1.ResumeLayout(false);
            toolStrip1.PerformLayout();
            c1SplitterPanel2.ResumeLayout(false);
            c1SplitterPanel2.PerformLayout();
            tsProduct.ResumeLayout(false);
            tsProduct.PerformLayout();
            panel1.ResumeLayout(false);
            panel1.PerformLayout();
            ((System.ComponentModel.ISupportInitialize)periodBox).EndInit();
            ((System.ComponentModel.ISupportInitialize)tbPlace).EndInit();
            c1SplitterPanel3.ResumeLayout(false);
            ((System.ComponentModel.ISupportInitialize)gridProducts).EndInit();
            ResumeLayout(false);
        }

        #endregion

        private Panel panel2;
        private ToolStrip toolStrip1;
        private ToolStripButton toolStripButtonRefresh;
        private Panel panel1;
        private CheckBox checkOnlyPresent;
        private Label lName;
        private TextBox txtName;
        private Label lDate;
        private SmartLib.PeriodBox periodBox;
        private Label lPlace;
        private GrpcWinForms.Controls.TreeBox.TreeBox tbPlace;
        private C1.Win.SplitContainer.C1SplitContainer c1SplitContainer1;
        private C1.Win.SplitContainer.C1SplitterPanel c1SplitterPanel2;
        private C1.Win.SplitContainer.C1SplitterPanel c1SplitterPanel1;
        private ToolStripSplitButton toolStripButtonLevels;
        private ToolStripButton toolStripButtonPath;
        private SmartLib.SmartGrid smartGrid1;
        private ToolStrip tsProduct;
        private ToolStripButton btnProductRefresh;
        private ToolStripButton btnTreeStruct;
        private ToolStripButton btnTransfer;
        private ToolStripLabel lblConfirmed;
        private ToolStripButton btnSelect;
        private WhStockOperationsControl operationsView;
        private SmartLib.SmartGrid gridProducts;
        private C1.Win.SplitContainer.C1SplitterPanel c1SplitterPanel3;
    }
}