namespace GrpcWinForms.Controls.UserPermissionsUI.Views.Forms
{
    partial class SubjectsManagerForm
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
            System.ComponentModel.ComponentResourceManager resources = new System.ComponentModel.ComponentResourceManager(typeof(SubjectsManagerForm));
            C1.Win.FlexGrid.FooterDescription footerDescription1 = new C1.Win.FlexGrid.FooterDescription();
            C1.Win.FlexGrid.AggregateDefinition aggregateDefinition1 = new C1.Win.FlexGrid.AggregateDefinition();
            C1.Win.FlexGrid.FooterDescription footerDescription2 = new C1.Win.FlexGrid.FooterDescription();
            C1.Win.FlexGrid.AggregateDefinition aggregateDefinition2 = new C1.Win.FlexGrid.AggregateDefinition();
            splitMain = new SplitContainer();
            gridSubjects = new SmartLib.SmartGrid(components);
            tsSubjects = new ToolStrip();
            btnAdd = new ToolStripButton();
            btnDuplicate = new ToolStripButton();
            btnEdit = new ToolStripButton();
            btnDelete = new ToolStripButton();
            btnRefresh = new ToolStripButton();
            splitDetails = new SplitContainer();
            gridRoles = new SmartLib.SmartGrid(components);
            lblRoles = new Label();
            rightsGrid = new GrpcWinForms.Controls.UserPermissionsUI.Views.Components.RoleRightsGrid();
            lblRights = new Label();
            ((System.ComponentModel.ISupportInitialize)splitMain).BeginInit();
            splitMain.Panel1.SuspendLayout();
            splitMain.Panel2.SuspendLayout();
            splitMain.SuspendLayout();
            ((System.ComponentModel.ISupportInitialize)gridSubjects).BeginInit();
            tsSubjects.SuspendLayout();
            ((System.ComponentModel.ISupportInitialize)splitDetails).BeginInit();
            splitDetails.Panel1.SuspendLayout();
            splitDetails.Panel2.SuspendLayout();
            splitDetails.SuspendLayout();
            ((System.ComponentModel.ISupportInitialize)gridRoles).BeginInit();
            SuspendLayout();
            // 
            // splitMain
            // 
            splitMain.Dock = DockStyle.Fill;
            splitMain.Location = new Point(0, 0);
            splitMain.Name = "splitMain";
            // 
            // splitMain.Panel1
            // 
            splitMain.Panel1.Controls.Add(gridSubjects);
            splitMain.Panel1.Controls.Add(tsSubjects);
            // 
            // splitMain.Panel2
            // 
            splitMain.Panel2.Controls.Add(splitDetails);
            splitMain.Size = new Size(1384, 661);
            splitMain.SplitterDistance = 611;
            splitMain.TabIndex = 0;
            // 
            // gridSubjects
            // 
            gridSubjects.AllowMerging = C1.Win.FlexGrid.AllowMergingEnum.FixedOnly;
            gridSubjects.AllowMergingFixed = C1.Win.FlexGrid.AllowMergingEnum.FixedOnly;
            gridSubjects.AllowNodeMove = false;
            gridSubjects.AutoGenerateColumns = false;
            gridSubjects.ColumnInfo = resources.GetString("gridSubjects.ColumnInfo");
            gridSubjects.Dock = DockStyle.Fill;
            gridSubjects.DrawMode = C1.Win.FlexGrid.DrawModeEnum.OwnerDraw;
            aggregateDefinition1.Aggregate = C1.Win.FlexGrid.AggregateEnum.Count;
            aggregateDefinition1.Caption = "Всего: ";
            aggregateDefinition1.Column = 1;
            footerDescription1.Aggregates.Add(aggregateDefinition1);
            gridSubjects.Footers.Descriptions.Add(footerDescription1);
            gridSubjects.Footers.Fixed = true;
            gridSubjects.IdName = null;
            gridSubjects.Location = new Point(0, 31);
            gridSubjects.Name = "gridSubjects";
            gridSubjects.Rows.Count = 2;
            gridSubjects.SelectedRows = (List<int>)resources.GetObject("gridSubjects.SelectedRows");
            gridSubjects.SelectionMode = C1.Win.FlexGrid.SelectionModeEnum.Row;
            gridSubjects.Size = new Size(611, 630);
            gridSubjects.SortingType = SmartLib.SortingType.Descending;
            gridSubjects.StyleInfo = resources.GetString("gridSubjects.StyleInfo");
            gridSubjects.TabIndex = 1;
            gridSubjects.SelChange += gridSubjects_SelChange;
            gridSubjects.DoubleClick += gridSubjects_DoubleClick;
            // 
            // tsSubjects
            // 
            tsSubjects.ImageScalingSize = new Size(24, 24);
            tsSubjects.Items.AddRange(new ToolStripItem[] { btnAdd, btnDuplicate, btnEdit, btnDelete, btnRefresh });
            tsSubjects.Location = new Point(0, 0);
            tsSubjects.Name = "tsSubjects";
            tsSubjects.Size = new Size(611, 31);
            tsSubjects.TabIndex = 0;
            // 
            // btnAdd
            // 
            btnAdd.DisplayStyle = ToolStripItemDisplayStyle.Image;
            btnAdd.Image = Properties.Resources.icons8_документ_50;
            btnAdd.ImageTransparentColor = Color.Magenta;
            btnAdd.Name = "btnAdd";
            btnAdd.Size = new Size(28, 28);
            btnAdd.Text = "Новый";
            btnAdd.Click += btnAdd_Click;
            // 
            // btnDuplicate
            // 
            btnDuplicate.DisplayStyle = ToolStripItemDisplayStyle.Image;
            btnDuplicate.Image = Properties.Resources.icons8_скопировать_50;
            btnDuplicate.ImageTransparentColor = Color.Magenta;
            btnDuplicate.Name = "btnDuplicate";
            btnDuplicate.Size = new Size(28, 28);
            btnDuplicate.Text = "Дублировать вместе с ролями";
            btnDuplicate.Click += btnDuplicate_Click;
            // 
            // btnEdit
            // 
            btnEdit.DisplayStyle = ToolStripItemDisplayStyle.Image;
            btnEdit.Image = Properties.Resources.icons8_редактирование_файла_50;
            btnEdit.ImageTransparentColor = Color.Magenta;
            btnEdit.Name = "btnEdit";
            btnEdit.Size = new Size(28, 28);
            btnEdit.Text = "Редактировать";
            btnEdit.Click += btnEdit_Click;
            // 
            // btnDelete
            // 
            btnDelete.DisplayStyle = ToolStripItemDisplayStyle.Image;
            btnDelete.Image = Properties.Resources.icons8_удалить_файл_50;
            btnDelete.ImageTransparentColor = Color.Magenta;
            btnDelete.Name = "btnDelete";
            btnDelete.Size = new Size(28, 28);
            btnDelete.Text = "Удалить";
            btnDelete.Click += btnDelete_Click;
            // 
            // btnRefresh
            // 
            btnRefresh.Alignment = ToolStripItemAlignment.Right;
            btnRefresh.Image = Properties.Resources.icons8_refresh_50;
            btnRefresh.ImageTransparentColor = Color.Magenta;
            btnRefresh.Name = "btnRefresh";
            btnRefresh.Size = new Size(89, 28);
            btnRefresh.Text = "Обновить";
            btnRefresh.Click += btnRefresh_Click;
            // 
            // splitDetails
            // 
            splitDetails.Dock = DockStyle.Fill;
            splitDetails.Location = new Point(0, 0);
            splitDetails.Name = "splitDetails";
            splitDetails.Orientation = Orientation.Horizontal;
            // 
            // splitDetails.Panel1
            // 
            splitDetails.Panel1.Controls.Add(gridRoles);
            splitDetails.Panel1.Controls.Add(lblRoles);
            // 
            // splitDetails.Panel2
            // 
            splitDetails.Panel2.Controls.Add(rightsGrid);
            splitDetails.Panel2.Controls.Add(lblRights);
            splitDetails.Size = new Size(769, 661);
            splitDetails.SplitterDistance = 230;
            splitDetails.TabIndex = 0;
            // 
            // gridRoles
            // 
            gridRoles.AllowMerging = C1.Win.FlexGrid.AllowMergingEnum.FixedOnly;
            gridRoles.AllowMergingFixed = C1.Win.FlexGrid.AllowMergingEnum.FixedOnly;
            gridRoles.AllowNodeMove = false;
            gridRoles.AutoGenerateColumns = false;
            gridRoles.ColumnInfo = resources.GetString("gridRoles.ColumnInfo");
            gridRoles.Dock = DockStyle.Fill;
            gridRoles.DrawMode = C1.Win.FlexGrid.DrawModeEnum.OwnerDraw;
            aggregateDefinition2.Aggregate = C1.Win.FlexGrid.AggregateEnum.Count;
            aggregateDefinition2.Caption = "Всего: ";
            aggregateDefinition2.Column = 2;
            footerDescription2.Aggregates.Add(aggregateDefinition2);
            gridRoles.Footers.Descriptions.Add(footerDescription2);
            gridRoles.Footers.Fixed = true;
            gridRoles.IdName = null;
            gridRoles.Location = new Point(0, 24);
            gridRoles.Name = "gridRoles";
            gridRoles.Rows.Count = 2;
            gridRoles.SelectedRows = (List<int>)resources.GetObject("gridRoles.SelectedRows");
            gridRoles.SelectionMode = C1.Win.FlexGrid.SelectionModeEnum.Row;
            gridRoles.Size = new Size(769, 206);
            gridRoles.SortingType = SmartLib.SortingType.Descending;
            gridRoles.StyleInfo = resources.GetString("gridRoles.StyleInfo");
            gridRoles.TabIndex = 1;
            gridRoles.AfterEdit += gridRoles_AfterEdit;
            // 
            // lblRoles
            // 
            lblRoles.Dock = DockStyle.Top;
            lblRoles.Location = new Point(0, 0);
            lblRoles.Name = "lblRoles";
            lblRoles.Padding = new Padding(4, 0, 0, 0);
            lblRoles.Size = new Size(769, 24);
            lblRoles.TabIndex = 0;
            lblRoles.Text = "Роли субъекта";
            lblRoles.TextAlign = ContentAlignment.MiddleLeft;
            // 
            // rightsGrid
            // 
            rightsGrid.Dock = DockStyle.Fill;
            rightsGrid.Location = new Point(0, 24);
            rightsGrid.Name = "rightsGrid";
            rightsGrid.ReadOnly = true;
            rightsGrid.Size = new Size(769, 403);
            rightsGrid.TabIndex = 1;
            // 
            // lblRights
            // 
            lblRights.Dock = DockStyle.Top;
            lblRights.Location = new Point(0, 0);
            lblRights.Name = "lblRights";
            lblRights.Padding = new Padding(4, 0, 0, 0);
            lblRights.Size = new Size(769, 24);
            lblRights.TabIndex = 0;
            lblRights.Text = "Итоговые права";
            lblRights.TextAlign = ContentAlignment.MiddleLeft;
            // 
            // SubjectsManagerForm
            // 
            AutoScaleDimensions = new SizeF(7F, 15F);
            AutoScaleMode = AutoScaleMode.Font;
            ClientSize = new Size(1384, 661);
            Controls.Add(splitMain);
            Name = "SubjectsManagerForm";
            Text = "Субъекты прав";
            Load += SubjectsManagerForm_Load;
            splitMain.Panel1.ResumeLayout(false);
            splitMain.Panel1.PerformLayout();
            splitMain.Panel2.ResumeLayout(false);
            ((System.ComponentModel.ISupportInitialize)splitMain).EndInit();
            splitMain.ResumeLayout(false);
            ((System.ComponentModel.ISupportInitialize)gridSubjects).EndInit();
            tsSubjects.ResumeLayout(false);
            tsSubjects.PerformLayout();
            splitDetails.Panel1.ResumeLayout(false);
            splitDetails.Panel2.ResumeLayout(false);
            ((System.ComponentModel.ISupportInitialize)splitDetails).EndInit();
            splitDetails.ResumeLayout(false);
            ((System.ComponentModel.ISupportInitialize)gridRoles).EndInit();
            ResumeLayout(false);
        }

        #endregion

        private SplitContainer splitMain;
        private SmartLib.SmartGrid gridSubjects;
        private ToolStrip tsSubjects;
        private ToolStripButton btnAdd;
        private ToolStripButton btnDuplicate;
        private ToolStripButton btnEdit;
        private ToolStripButton btnDelete;
        private ToolStripButton btnRefresh;
        private SplitContainer splitDetails;
        private SmartLib.SmartGrid gridRoles;
        private Label lblRoles;
        private GrpcWinForms.Controls.UserPermissionsUI.Views.Components.RoleRightsGrid rightsGrid;
        private Label lblRights;
    }
}
