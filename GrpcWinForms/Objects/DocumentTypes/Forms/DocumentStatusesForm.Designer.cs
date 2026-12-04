namespace GrpcWinForms.Objects.DocumentTypes.Forms
{
    partial class DocumentStatusesForm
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
            System.ComponentModel.ComponentResourceManager resources = new System.ComponentModel.ComponentResourceManager(typeof(DocumentStatusesForm));
            panel2 = new Panel();
            grid = new SmartLib.SmartGrid(components);
            toolStrip1 = new ToolStrip();
            toolStripButtonNew = new ToolStripButton();
            toolStripButtonDouble = new ToolStripButton();
            toolStripButtonEdit = new ToolStripButton();
            toolStripButtonDelete = new ToolStripButton();
            toolStripButtonRefresh = new ToolStripButton();
            toolStripSeparator1 = new ToolStripSeparator();
            c1Ribbon1 = new C1.Win.Ribbon.C1Ribbon();
            ribbonApplicationMenu1 = new C1.Win.Ribbon.RibbonApplicationMenu();
            ribbonQat1 = new C1.Win.Ribbon.RibbonQat();
            ribbonConfigToolBar1 = new C1.Win.Ribbon.RibbonConfigToolBar();
            ribbonTopToolBar1 = new C1.Win.Ribbon.RibbonTopToolBar();
            ribbonBottomToolBar1 = new C1.Win.Ribbon.RibbonBottomToolBar();
            ribbonTab1 = new C1.Win.Ribbon.RibbonTab();
            ribbonGroup1 = new C1.Win.Ribbon.RibbonGroup();
            ribbonToolBar1 = new C1.Win.Ribbon.RibbonToolBar();
            New = new C1.Win.Ribbon.RibbonButton();
            Edit = new C1.Win.Ribbon.RibbonButton();
            Delete = new C1.Win.Ribbon.RibbonButton();
            panel2.SuspendLayout();
            ((System.ComponentModel.ISupportInitialize)grid).BeginInit();
            toolStrip1.SuspendLayout();
            ((System.ComponentModel.ISupportInitialize)c1Ribbon1).BeginInit();
            SuspendLayout();
            // 
            // panel2
            // 
            panel2.Controls.Add(c1Ribbon1);
            panel2.Controls.Add(grid);
            panel2.Controls.Add(toolStrip1);
            panel2.Dock = DockStyle.Fill;
            panel2.Location = new Point(0, 0);
            panel2.Name = "panel2";
            panel2.Size = new Size(995, 450);
            panel2.TabIndex = 3;
            // 
            // grid
            // 
            grid.AllowDragging = C1.Win.FlexGrid.AllowDraggingEnum.None;
            grid.AllowEditing = false;
            grid.AllowMerging = C1.Win.FlexGrid.AllowMergingEnum.FixedOnly;
            grid.AllowMergingFixed = C1.Win.FlexGrid.AllowMergingEnum.FixedOnly;
            grid.AllowNodeMove = false;
            grid.AllowResizing = C1.Win.FlexGrid.AllowResizingEnum.Both;
            grid.AutoGenerateColumns = false;
            grid.ColumnInfo = resources.GetString("grid.ColumnInfo");
            grid.DrawMode = C1.Win.FlexGrid.DrawModeEnum.OwnerDraw;
            grid.Footers.Fixed = true;
            grid.IdName = null;
            grid.Location = new Point(0, 228);
            grid.Name = "grid";
            grid.SelectedRows = (List<int>)resources.GetObject("grid.SelectedRows");
            grid.SelectionMode = C1.Win.FlexGrid.SelectionModeEnum.Row;
            grid.Size = new Size(367, 222);
            grid.SortingType = SmartLib.SortingType.Descending;
            grid.StyleInfo = resources.GetString("grid.StyleInfo");
            grid.TabIndex = 3;
            // 
            // toolStrip1
            // 
            toolStrip1.Dock = DockStyle.None;
            toolStrip1.ImageScalingSize = new Size(24, 24);
            toolStrip1.Items.AddRange(new ToolStripItem[] { toolStripButtonNew, toolStripButtonDouble, toolStripButtonEdit, toolStripButtonDelete, toolStripButtonRefresh, toolStripSeparator1 });
            toolStrip1.Location = new Point(9, 79);
            toolStrip1.Name = "toolStrip1";
            toolStrip1.Size = new Size(219, 31);
            toolStrip1.TabIndex = 1;
            toolStrip1.Text = "toolStrip1";
            // 
            // toolStripButtonNew
            // 
            toolStripButtonNew.DisplayStyle = ToolStripItemDisplayStyle.Image;
            toolStripButtonNew.Image = Properties.Resources.icons8_документ_50;
            toolStripButtonNew.ImageTransparentColor = Color.Magenta;
            toolStripButtonNew.Name = "toolStripButtonNew";
            toolStripButtonNew.Size = new Size(28, 28);
            toolStripButtonNew.Text = "Новый";
            // 
            // toolStripButtonDouble
            // 
            toolStripButtonDouble.DisplayStyle = ToolStripItemDisplayStyle.Image;
            toolStripButtonDouble.Enabled = false;
            toolStripButtonDouble.Image = Properties.Resources.icons8_скопировать_50;
            toolStripButtonDouble.ImageTransparentColor = Color.Magenta;
            toolStripButtonDouble.Name = "toolStripButtonDouble";
            toolStripButtonDouble.Size = new Size(28, 28);
            toolStripButtonDouble.Text = "Дублировать";
            // 
            // toolStripButtonEdit
            // 
            toolStripButtonEdit.DisplayStyle = ToolStripItemDisplayStyle.Image;
            toolStripButtonEdit.Image = Properties.Resources.icons8_редактирование_файла_50;
            toolStripButtonEdit.ImageTransparentColor = Color.Magenta;
            toolStripButtonEdit.Name = "toolStripButtonEdit";
            toolStripButtonEdit.Size = new Size(28, 28);
            toolStripButtonEdit.Text = "Редактировать";
            // 
            // toolStripButtonDelete
            // 
            toolStripButtonDelete.DisplayStyle = ToolStripItemDisplayStyle.Image;
            toolStripButtonDelete.Image = Properties.Resources.icons8_удалить_файл_50;
            toolStripButtonDelete.ImageTransparentColor = Color.Magenta;
            toolStripButtonDelete.Name = "toolStripButtonDelete";
            toolStripButtonDelete.Size = new Size(28, 28);
            toolStripButtonDelete.Text = "Удалить";
            // 
            // toolStripButtonRefresh
            // 
            toolStripButtonRefresh.Alignment = ToolStripItemAlignment.Right;
            toolStripButtonRefresh.Image = Properties.Resources.icons8_refresh_50;
            toolStripButtonRefresh.ImageTransparentColor = Color.Magenta;
            toolStripButtonRefresh.Name = "toolStripButtonRefresh";
            toolStripButtonRefresh.Size = new Size(89, 28);
            toolStripButtonRefresh.Text = "Обновить";
            // 
            // toolStripSeparator1
            // 
            toolStripSeparator1.Name = "toolStripSeparator1";
            toolStripSeparator1.Size = new Size(6, 31);
            // 
            // c1Ribbon1
            // 
            c1Ribbon1.ApplicationMenuHolder = ribbonApplicationMenu1;
            c1Ribbon1.BottomToolBarHolder = ribbonBottomToolBar1;
            c1Ribbon1.ConfigToolBarHolder = ribbonConfigToolBar1;
            c1Ribbon1.Location = new Point(0, 0);
            c1Ribbon1.Name = "c1Ribbon1";
            c1Ribbon1.QatHolder = ribbonQat1;
            c1Ribbon1.Size = new Size(995, 161);
            c1Ribbon1.Tabs.Add(ribbonTab1);
            c1Ribbon1.TopToolBarHolder = ribbonTopToolBar1;
            // 
            // ribbonApplicationMenu1
            // 
            ribbonApplicationMenu1.Name = "ribbonApplicationMenu1";
            // 
            // ribbonQat1
            // 
            ribbonQat1.Name = "ribbonQat1";
            // 
            // ribbonConfigToolBar1
            // 
            ribbonConfigToolBar1.Name = "ribbonConfigToolBar1";
            // 
            // ribbonTopToolBar1
            // 
            ribbonTopToolBar1.Name = "ribbonTopToolBar1";
            // 
            // ribbonBottomToolBar1
            // 
            ribbonBottomToolBar1.Name = "ribbonBottomToolBar1";
            // 
            // ribbonTab1
            // 
            ribbonTab1.Groups.Add(ribbonGroup1);
            ribbonTab1.Name = "ribbonTab1";
            ribbonTab1.Text = "Редактирование";
            // 
            // ribbonGroup1
            // 
            ribbonGroup1.Items.Add(ribbonToolBar1);
            ribbonGroup1.Items.Add(New);
            ribbonGroup1.Items.Add(Edit);
            ribbonGroup1.Items.Add(Delete);
            ribbonGroup1.Name = "ribbonGroup1";
            ribbonGroup1.Text = "Редактрование";
            // 
            // ribbonToolBar1
            // 
            ribbonToolBar1.Name = "ribbonToolBar1";
            // 
            // New
            // 
            New.IconSet.Add(new C1.Framework.C1BitmapIcon("DefaultImage", new Size(16, 16), Color.Transparent, "DefaultImage", -1));
            New.IconSet.Add(new C1.Framework.C1BitmapIcon("BlankPage", new Size(32, 32), Color.Transparent, "Preset_LargeImages", -1));
            New.Name = "New";
            New.Text = "New";
            // 
            // Edit
            // 
            Edit.IconSet.Add(new C1.Framework.C1BitmapIcon("DefaultImage", new Size(16, 16), Color.Transparent, "DefaultImage", -1));
            Edit.IconSet.Add(new C1.Framework.C1BitmapIcon("Edit", new Size(32, 32), Color.Transparent, "Preset_LargeImages", -1));
            Edit.Name = "Edit";
            Edit.Text = "Edit";
            // 
            // Delete
            // 
            Delete.IconSet.Add(new C1.Framework.C1BitmapIcon("DefaultImage", new Size(16, 16), Color.Transparent, "DefaultImage", -1));
            Delete.IconSet.Add(new C1.Framework.C1BitmapIcon("Delete", new Size(32, 32), Color.Transparent, "Preset_LargeImages", -1));
            Delete.Name = "Delete";
            Delete.Text = "Delete";
            // 
            // DocumentStatusesForm
            // 
            AutoScaleDimensions = new SizeF(7F, 15F);
            AutoScaleMode = AutoScaleMode.Font;
            ClientSize = new Size(995, 450);
            Controls.Add(panel2);
            Name = "DocumentStatusesForm";
            Text = "Статусы ";
            panel2.ResumeLayout(false);
            panel2.PerformLayout();
            ((System.ComponentModel.ISupportInitialize)grid).EndInit();
            toolStrip1.ResumeLayout(false);
            toolStrip1.PerformLayout();
            ((System.ComponentModel.ISupportInitialize)c1Ribbon1).EndInit();
            ResumeLayout(false);
        }

        #endregion

        private Panel panel2;
        private SmartLib.SmartGrid grid;
        private ToolStrip toolStrip1;
        private ToolStripButton toolStripButtonNew;
        private ToolStripButton toolStripButtonDouble;
        private ToolStripButton toolStripButtonEdit;
        private ToolStripButton toolStripButtonDelete;
        private ToolStripButton toolStripButtonRefresh;
        private ToolStripSeparator toolStripSeparator1;
        private C1.Win.Ribbon.C1Ribbon c1Ribbon1;
        private C1.Win.Ribbon.RibbonApplicationMenu ribbonApplicationMenu1;
        private C1.Win.Ribbon.RibbonBottomToolBar ribbonBottomToolBar1;
        private C1.Win.Ribbon.RibbonConfigToolBar ribbonConfigToolBar1;
        private C1.Win.Ribbon.RibbonQat ribbonQat1;
        private C1.Win.Ribbon.RibbonTab ribbonTab1;
        private C1.Win.Ribbon.RibbonGroup ribbonGroup1;
        private C1.Win.Ribbon.RibbonTopToolBar ribbonTopToolBar1;
        private C1.Win.Ribbon.RibbonToolBar ribbonToolBar1;
        private C1.Win.Ribbon.RibbonButton New;
        private C1.Win.Ribbon.RibbonButton Edit;
        private C1.Win.Ribbon.RibbonButton Delete;
    }
}