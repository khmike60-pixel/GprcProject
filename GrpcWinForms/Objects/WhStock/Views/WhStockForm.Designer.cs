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
            C1.Win.FlexGrid.FooterDescription footerDescription3 = new C1.Win.FlexGrid.FooterDescription();
            C1.Win.FlexGrid.AggregateDefinition aggregateDefinition3 = new C1.Win.FlexGrid.AggregateDefinition();
            C1.Win.FlexGrid.FooterDescription footerDescription1 = new C1.Win.FlexGrid.FooterDescription();
            C1.Win.FlexGrid.AggregateDefinition aggregateDefinition1 = new C1.Win.FlexGrid.AggregateDefinition();
            panel2 = new Panel();
            c1SplitContainer1 = new C1.Win.SplitContainer.C1SplitContainer();
            c1SplitterPanel2 = new C1.Win.SplitContainer.C1SplitterPanel();
            gridProducts = new SmartLib.SmartGrid(components);
            tsProduct = new ToolStrip();
            btnProductRefresh = new ToolStripButton();
            btnTreeStruct = new ToolStripButton();
            c1SplitterPanel1 = new C1.Win.SplitContainer.C1SplitterPanel();
            smartGrid1 = new SmartLib.SmartGrid(components);
            toolStrip1 = new ToolStrip();
            toolStripButtonRefresh = new ToolStripButton();
            toolStripButtonLevels = new ToolStripSplitButton();
            toolStripButtonPath = new ToolStripButton();
            panel1 = new Panel();
            checkOnlyPresent = new CheckBox();
            lName = new Label();
            txtName = new TextBox();
            lDate = new Label();
            tbDate = new C1.Win.Calendar.C1DateEdit();
            lPlace = new Label();
            tbPlace = new GrpcWinForms.Controls.TreeBox.TreeBox(components);
            panel2.SuspendLayout();
            ((System.ComponentModel.ISupportInitialize)c1SplitContainer1).BeginInit();
            c1SplitContainer1.SuspendLayout();
            c1SplitterPanel2.SuspendLayout();
            ((System.ComponentModel.ISupportInitialize)gridProducts).BeginInit();
            tsProduct.SuspendLayout();
            c1SplitterPanel1.SuspendLayout();
            ((System.ComponentModel.ISupportInitialize)smartGrid1).BeginInit();
            toolStrip1.SuspendLayout();
            panel1.SuspendLayout();
            ((System.ComponentModel.ISupportInitialize)tbDate).BeginInit();
            ((System.ComponentModel.ISupportInitialize)tbPlace).BeginInit();
            SuspendLayout();
            // 
            // panel2
            // 
            panel2.Controls.Add(c1SplitContainer1);
            panel2.Dock = DockStyle.Fill;
            panel2.Location = new Point(0, 36);
            panel2.Name = "panel2";
            panel2.Size = new Size(1088, 414);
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
            c1SplitContainer1.Panels.Add(c1SplitterPanel2);
            c1SplitContainer1.Panels.Add(c1SplitterPanel1);
            c1SplitContainer1.Size = new Size(1088, 414);
            c1SplitContainer1.SplitterWidth = 2;
            c1SplitContainer1.TabIndex = 3;
            // 
            // c1SplitterPanel2
            // 
            c1SplitterPanel2.Collapsible = true;
            c1SplitterPanel2.Controls.Add(gridProducts);
            c1SplitterPanel2.Controls.Add(tsProduct);
            c1SplitterPanel2.Dock = C1.Win.SplitContainer.PanelDockStyle.Right;
            c1SplitterPanel2.Location = new Point(309, 0);
            c1SplitterPanel2.Name = "c1SplitterPanel2";
            c1SplitterPanel2.Size = new Size(679, 414);
            c1SplitterPanel2.SizeRatio = 70D;
            c1SplitterPanel2.TabIndex = 1;
            c1SplitterPanel2.Width = 690;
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
            aggregateDefinition3.Aggregate = C1.Win.FlexGrid.AggregateEnum.Count;
            aggregateDefinition3.Caption = "Всего: ";
            aggregateDefinition3.Column = 1;
            footerDescription3.Aggregates.Add(aggregateDefinition3);
            gridProducts.Footers.Descriptions.Add(footerDescription3);
            gridProducts.Footers.Fixed = true;
            gridProducts.IdName = null;
            gridProducts.Location = new Point(0, 31);
            gridProducts.Name = "gridProducts";
            gridProducts.Rows.Count = 51;
            gridProducts.SelectedRows = (List<int>)resources.GetObject("gridProducts.SelectedRows");
            gridProducts.SelectionMode = C1.Win.FlexGrid.SelectionModeEnum.Row;
            gridProducts.Size = new Size(679, 383);
            gridProducts.SortingType = SmartLib.SortingType.Descending;
            gridProducts.StyleInfo = resources.GetString("gridProducts.StyleInfo");
            gridProducts.TabIndex = 0;
            // 
            // tsProduct
            // 
            tsProduct.ImageScalingSize = new Size(24, 24);
            tsProduct.Items.AddRange(new ToolStripItem[] { btnProductRefresh, btnTreeStruct });
            tsProduct.Location = new Point(0, 0);
            tsProduct.Name = "tsProduct";
            tsProduct.Size = new Size(679, 31);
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
            // c1SplitterPanel1
            // 
            c1SplitterPanel1.Collapsible = true;
            c1SplitterPanel1.Controls.Add(smartGrid1);
            c1SplitterPanel1.Controls.Add(toolStrip1);
            c1SplitterPanel1.Dock = C1.Win.SplitContainer.PanelDockStyle.Left;
            c1SplitterPanel1.KeepRelativeSize = false;
            c1SplitterPanel1.Location = new Point(0, 0);
            c1SplitterPanel1.Name = "c1SplitterPanel1";
            c1SplitterPanel1.Size = new Size(296, 414);
            c1SplitterPanel1.SizeRatio = 30D;
            c1SplitterPanel1.TabIndex = 0;
            c1SplitterPanel1.Width = 296;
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
            smartGrid1.Size = new Size(296, 383);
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
            toolStrip1.Size = new Size(296, 31);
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
            // panel1
            // 
            panel1.Controls.Add(checkOnlyPresent);
            panel1.Controls.Add(lName);
            panel1.Controls.Add(txtName);
            panel1.Controls.Add(lDate);
            panel1.Controls.Add(tbDate);
            panel1.Controls.Add(lPlace);
            panel1.Controls.Add(tbPlace);
            panel1.Dock = DockStyle.Top;
            panel1.Location = new Point(0, 0);
            panel1.Name = "panel1";
            panel1.Size = new Size(1088, 36);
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
            checkOnlyPresent.Size = new Size(131, 19);
            checkOnlyPresent.TabIndex = 6;
            checkOnlyPresent.Text = "Только с остатком";
            checkOnlyPresent.UseVisualStyleBackColor = true;
            // 
            // lName
            // 
            lName.AutoSize = true;
            lName.Location = new Point(476, 10);
            lName.Name = "lName";
            lName.Size = new Size(93, 15);
            lName.TabIndex = 4;
            lName.Text = "Наименование:";
            // 
            // txtName
            // 
            txtName.Location = new Point(575, 6);
            txtName.Name = "txtName";
            txtName.PlaceholderText = "Наименование краткое или полное";
            txtName.Size = new Size(272, 23);
            txtName.TabIndex = 5;
            // 
            // lDate
            // 
            lDate.AutoSize = true;
            lDate.Location = new Point(20, 10);
            lDate.Name = "lDate";
            lDate.Size = new Size(52, 15);
            lDate.TabIndex = 0;
            lDate.Text = "На дату:";
            // 
            // tbDate
            // 
            tbDate.ButtonsSettings.UpDownButton.Visible = false;
            tbDate.Calendar.MaxDate = new DateTime(2099, 12, 31, 23, 59, 0, 0);
            tbDate.Calendar.MinDate = new DateTime(2000, 1, 1, 0, 0, 0, 0);
            tbDate.DisplayFormat.FormatType = C1.Win.Input.FormatType.ShortDate;
            tbDate.DisplayFormat.Inherit = C1.Win.Input.FormatInfoInheritProperties.CustomFormat | C1.Win.Input.FormatInfoInheritProperties.NullText | C1.Win.Input.FormatInfoInheritProperties.EmptyAsNull | C1.Win.Input.FormatInfoInheritProperties.TrimStart | C1.Win.Input.FormatInfoInheritProperties.TrimEnd | C1.Win.Input.FormatInfoInheritProperties.CalendarType;
            tbDate.EditFormat.FormatType = C1.Win.Input.FormatType.ShortDate;
            tbDate.EditFormat.Inherit = C1.Win.Input.FormatInfoInheritProperties.CustomFormat | C1.Win.Input.FormatInfoInheritProperties.NullText | C1.Win.Input.FormatInfoInheritProperties.EmptyAsNull | C1.Win.Input.FormatInfoInheritProperties.TrimStart | C1.Win.Input.FormatInfoInheritProperties.TrimEnd | C1.Win.Input.FormatInfoInheritProperties.CalendarType;
            tbDate.FormatType = C1.Win.Input.FormatType.ShortDate;
            tbDate.Location = new Point(78, 6);
            tbDate.Name = "tbDate";
            tbDate.Size = new Size(100, 23);
            tbDate.TabIndex = 1;
            // 
            // lPlace
            // 
            lPlace.AutoSize = true;
            lPlace.Location = new Point(196, 10);
            lPlace.Name = "lPlace";
            lPlace.Size = new Size(43, 15);
            lPlace.TabIndex = 2;
            lPlace.Text = "Склад:";
            // 
            // tbPlace
            // 
            tbPlace.Location = new Point(246, 6);
            tbPlace.Name = "tbPlace";
            tbPlace.Placeholder = "Все склады";
            tbPlace.Size = new Size(210, 23);
            tbPlace.TabIndex = 3;
            tbPlace.Value = "";
            // 
            // WhStockForm
            // 
            AutoScaleDimensions = new SizeF(7F, 15F);
            AutoScaleMode = AutoScaleMode.Font;
            ClientSize = new Size(1088, 450);
            Controls.Add(panel2);
            Controls.Add(panel1);
            Name = "WhStockForm";
            Text = "Остатки";
            Load += WhStockForm_Load;
            panel2.ResumeLayout(false);
            ((System.ComponentModel.ISupportInitialize)c1SplitContainer1).EndInit();
            c1SplitContainer1.ResumeLayout(false);
            c1SplitterPanel2.ResumeLayout(false);
            c1SplitterPanel2.PerformLayout();
            ((System.ComponentModel.ISupportInitialize)gridProducts).EndInit();
            tsProduct.ResumeLayout(false);
            tsProduct.PerformLayout();
            c1SplitterPanel1.ResumeLayout(false);
            c1SplitterPanel1.PerformLayout();
            ((System.ComponentModel.ISupportInitialize)smartGrid1).EndInit();
            toolStrip1.ResumeLayout(false);
            toolStrip1.PerformLayout();
            ((System.ComponentModel.ISupportInitialize)tbDate).EndInit();
            ((System.ComponentModel.ISupportInitialize)tbPlace).EndInit();
            panel1.ResumeLayout(false);
            panel1.PerformLayout();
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
        private C1.Win.Calendar.C1DateEdit tbDate;
        private Label lPlace;
        private GrpcWinForms.Controls.TreeBox.TreeBox tbPlace;
        private C1.Win.SplitContainer.C1SplitContainer c1SplitContainer1;
        private C1.Win.SplitContainer.C1SplitterPanel c1SplitterPanel2;
        private C1.Win.SplitContainer.C1SplitterPanel c1SplitterPanel1;
        private ToolStripSplitButton toolStripButtonLevels;
        private ToolStripButton toolStripButtonPath;
        private SmartLib.SmartGrid smartGrid1;
        private SmartLib.SmartGrid gridProducts;
        private ToolStrip tsProduct;
        private ToolStripButton btnProductRefresh;
        private ToolStripButton btnTreeStruct;
    }
}