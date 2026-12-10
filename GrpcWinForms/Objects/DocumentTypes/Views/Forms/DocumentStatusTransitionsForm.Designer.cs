namespace GrpcWinForms.Objects.DocumentTypes.Views.Forms
{
    partial class DocumentStatusTransitionsForm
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
            toolStrip1 = new ToolStrip();
            btnRefresh = new ToolStripButton();
            gridMatrix = new C1.Win.FlexGrid.C1FlexGrid();
            labelWarnings = new Label();
            toolStrip1.SuspendLayout();
            ((System.ComponentModel.ISupportInitialize)gridMatrix).BeginInit();
            SuspendLayout();
            // 
            // toolStrip1
            // 
            toolStrip1.ImageScalingSize = new Size(24, 24);
            toolStrip1.Items.AddRange(new ToolStripItem[] { btnRefresh });
            toolStrip1.Location = new Point(0, 0);
            toolStrip1.Name = "toolStrip1";
            toolStrip1.Size = new Size(700, 31);
            toolStrip1.TabIndex = 0;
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
            // gridMatrix
            // 
            gridMatrix.AllowEditing = false;
            gridMatrix.AllowResizing = C1.Win.FlexGrid.AllowResizingEnum.Columns;
            gridMatrix.AllowSorting = C1.Win.FlexGrid.AllowSortingEnum.None;
            gridMatrix.Dock = DockStyle.Fill;
            gridMatrix.Location = new Point(0, 31);
            gridMatrix.Name = "gridMatrix";
            gridMatrix.Rows.DefaultSize = 22;
            gridMatrix.SelectionMode = C1.Win.FlexGrid.SelectionModeEnum.Cell;
            gridMatrix.Size = new Size(700, 305);
            gridMatrix.TabIndex = 1;
            gridMatrix.MouseClick += gridMatrix_MouseClick;
            // 
            // labelWarnings
            // 
            labelWarnings.Dock = DockStyle.Bottom;
            labelWarnings.Location = new Point(0, 336);
            labelWarnings.Name = "labelWarnings";
            labelWarnings.Padding = new Padding(6, 4, 6, 4);
            labelWarnings.Size = new Size(700, 64);
            labelWarnings.TabIndex = 2;
            // 
            // DocumentStatusTransitionsForm
            // 
            AutoScaleDimensions = new SizeF(7F, 15F);
            AutoScaleMode = AutoScaleMode.Font;
            ClientSize = new Size(700, 400);
            Controls.Add(gridMatrix);
            Controls.Add(labelWarnings);
            Controls.Add(toolStrip1);
            MinimizeBox = false;
            Name = "DocumentStatusTransitionsForm";
            ShowInTaskbar = false;
            StartPosition = FormStartPosition.CenterParent;
            Text = "Схема переходов";
            Load += DocumentStatusTransitionsForm_Load;
            toolStrip1.ResumeLayout(false);
            toolStrip1.PerformLayout();
            ((System.ComponentModel.ISupportInitialize)gridMatrix).EndInit();
            ResumeLayout(false);
            PerformLayout();
        }

        #endregion

        private ToolStrip toolStrip1;
        private ToolStripButton btnRefresh;
        private C1.Win.FlexGrid.C1FlexGrid gridMatrix;
        private Label labelWarnings;
    }
}
