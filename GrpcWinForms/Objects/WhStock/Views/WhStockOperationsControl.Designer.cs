namespace GrpcWinForms.Objects.WhStock.Views
{
    partial class WhStockOperationsControl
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

        #region Component Designer generated code

        /// <summary> 
        /// Required method for Designer support - do not modify 
        /// the contents of this method with the code editor.
        /// </summary>
        private void InitializeComponent()
        {
            components = new System.ComponentModel.Container();
            System.ComponentModel.ComponentResourceManager resources = new System.ComponentModel.ComponentResourceManager(typeof(WhStockOperationsControl));
            C1.Win.FlexGrid.FooterDescription footerDescription1 = new C1.Win.FlexGrid.FooterDescription();
            C1.Win.FlexGrid.AggregateDefinition aggregateDefinition1 = new C1.Win.FlexGrid.AggregateDefinition();
            C1.Win.FlexGrid.FooterDescription footerDescription2 = new C1.Win.FlexGrid.FooterDescription();
            C1.Win.FlexGrid.AggregateDefinition aggregateDefinition2 = new C1.Win.FlexGrid.AggregateDefinition();
            tabs = new TabControl();
            pageOperations = new TabPage();
            gridOperations = new SmartLib.SmartGrid(components);
            pageReserves = new TabPage();
            gridReserves = new SmartLib.SmartGrid(components);
            tabs.SuspendLayout();
            pageOperations.SuspendLayout();
            ((System.ComponentModel.ISupportInitialize)gridOperations).BeginInit();
            pageReserves.SuspendLayout();
            ((System.ComponentModel.ISupportInitialize)gridReserves).BeginInit();
            SuspendLayout();
            // 
            // tabs
            // 
            tabs.Controls.Add(pageOperations);
            tabs.Controls.Add(pageReserves);
            tabs.Dock = DockStyle.Fill;
            tabs.Location = new Point(0, 0);
            tabs.Name = "tabs";
            tabs.SelectedIndex = 0;
            tabs.Size = new Size(800, 200);
            tabs.TabIndex = 1;
            // 
            // pageOperations
            // 
            pageOperations.Controls.Add(gridOperations);
            pageOperations.Location = new Point(4, 24);
            pageOperations.Name = "pageOperations";
            pageOperations.Padding = new Padding(3);
            pageOperations.Size = new Size(792, 172);
            pageOperations.TabIndex = 0;
            pageOperations.Text = "Операции";
            pageOperations.UseVisualStyleBackColor = true;
            // 
            // gridOperations
            // 
            gridOperations.AllowEditing = false;
            gridOperations.AllowMerging = C1.Win.FlexGrid.AllowMergingEnum.FixedOnly;
            gridOperations.AllowMergingFixed = C1.Win.FlexGrid.AllowMergingEnum.FixedOnly;
            gridOperations.AllowNodeMove = false;
            gridOperations.AllowSorting = C1.Win.FlexGrid.AllowSortingEnum.None;
            gridOperations.AutoGenerateColumns = false;
            gridOperations.ColumnInfo = resources.GetString("gridOperations.ColumnInfo");
            gridOperations.Dock = DockStyle.Fill;
            gridOperations.DrawMode = C1.Win.FlexGrid.DrawModeEnum.OwnerDraw;
            aggregateDefinition1.Aggregate = C1.Win.FlexGrid.AggregateEnum.Count;
            aggregateDefinition1.Caption = "Всего: ";
            aggregateDefinition1.Column = 3;
            footerDescription1.Aggregates.Add(aggregateDefinition1);
            gridOperations.Footers.Descriptions.Add(footerDescription1);
            gridOperations.Footers.Fixed = true;
            gridOperations.IdName = null;
            gridOperations.Location = new Point(3, 3);
            gridOperations.Name = "gridOperations";
            gridOperations.Rows.Count = 2;
            gridOperations.SelectedRows = (List<int>)resources.GetObject("gridOperations.SelectedRows");
            gridOperations.SelectionMode = C1.Win.FlexGrid.SelectionModeEnum.Row;
            gridOperations.Size = new Size(786, 166);
            gridOperations.SortingType = SmartLib.SortingType.Descending;
            gridOperations.StyleInfo = resources.GetString("gridOperations.StyleInfo");
            gridOperations.TabIndex = 0;
            gridOperations.DoubleClick += grid_DoubleClick;
            // 
            // pageReserves
            // 
            pageReserves.Controls.Add(gridReserves);
            pageReserves.Location = new Point(4, 24);
            pageReserves.Name = "pageReserves";
            pageReserves.Padding = new Padding(3);
            pageReserves.Size = new Size(792, 172);
            pageReserves.TabIndex = 1;
            pageReserves.Text = "Бронь";
            pageReserves.UseVisualStyleBackColor = true;
            // 
            // gridReserves
            // 
            gridReserves.AllowEditing = false;
            gridReserves.AllowMerging = C1.Win.FlexGrid.AllowMergingEnum.FixedOnly;
            gridReserves.AllowMergingFixed = C1.Win.FlexGrid.AllowMergingEnum.FixedOnly;
            gridReserves.AllowNodeMove = false;
            gridReserves.AllowSorting = C1.Win.FlexGrid.AllowSortingEnum.None;
            gridReserves.AutoGenerateColumns = false;
            gridReserves.ColumnInfo = resources.GetString("gridReserves.ColumnInfo");
            gridReserves.Dock = DockStyle.Fill;
            gridReserves.DrawMode = C1.Win.FlexGrid.DrawModeEnum.OwnerDraw;
            aggregateDefinition2.Aggregate = C1.Win.FlexGrid.AggregateEnum.Count;
            aggregateDefinition2.Caption = "Всего: ";
            aggregateDefinition2.Column = 3;
            footerDescription2.Aggregates.Add(aggregateDefinition2);
            gridReserves.Footers.Descriptions.Add(footerDescription2);
            gridReserves.Footers.Fixed = true;
            gridReserves.IdName = null;
            gridReserves.Location = new Point(3, 3);
            gridReserves.Name = "gridReserves";
            gridReserves.Rows.Count = 2;
            gridReserves.SelectedRows = (List<int>)resources.GetObject("gridReserves.SelectedRows");
            gridReserves.SelectionMode = C1.Win.FlexGrid.SelectionModeEnum.Row;
            gridReserves.Size = new Size(786, 166);
            gridReserves.SortingType = SmartLib.SortingType.Descending;
            gridReserves.StyleInfo = resources.GetString("gridReserves.StyleInfo");
            gridReserves.TabIndex = 0;
            gridReserves.DoubleClick += grid_DoubleClick;
            // 
            // WhStockOperationsControl
            // 
            AutoScaleDimensions = new SizeF(7F, 15F);
            AutoScaleMode = AutoScaleMode.Font;
            Controls.Add(tabs);
            Name = "WhStockOperationsControl";
            Size = new Size(800, 200);
            tabs.ResumeLayout(false);
            pageOperations.ResumeLayout(false);
            ((System.ComponentModel.ISupportInitialize)gridOperations).EndInit();
            pageReserves.ResumeLayout(false);
            ((System.ComponentModel.ISupportInitialize)gridReserves).EndInit();
            ResumeLayout(false);
        }

        #endregion

        private TabControl tabs;
        private TabPage pageOperations;
        private SmartLib.SmartGrid gridOperations;
        private TabPage pageReserves;
        private SmartLib.SmartGrid gridReserves;
    }
}
