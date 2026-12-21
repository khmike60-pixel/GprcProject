namespace GrpcWinForms.Objects.Statuses.Views
{
    partial class SetStatusForm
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
            lDocument = new Label();
            lNumberDate = new Label();
            lCurrentCaption = new Label();
            lCurrent = new Label();
            gridHistory = new C1.Win.FlexGrid.C1FlexGrid();
            lDate = new Label();
            dtStatus = new DateTimePicker();
            lReason = new Label();
            tbReason = new TextBox();
            pnlTransitions = new FlowLayoutPanel();
            btnClose = new Button();
            ((System.ComponentModel.ISupportInitialize)gridHistory).BeginInit();
            SuspendLayout();
            // 
            // lDocument
            // 
            lDocument.AutoSize = true;
            lDocument.Location = new Point(12, 12);
            lDocument.Name = "lDocument";
            lDocument.Size = new Size(62, 15);
            lDocument.TabIndex = 0;
            lDocument.Text = "Документ:";
            // 
            // lNumberDate
            // 
            lNumberDate.AutoSize = true;
            lNumberDate.Font = new Font("Segoe UI", 9F, FontStyle.Bold);
            lNumberDate.Location = new Point(120, 12);
            lNumberDate.Name = "lNumberDate";
            lNumberDate.Size = new Size(0, 15);
            lNumberDate.TabIndex = 1;
            // 
            // lCurrentCaption
            // 
            lCurrentCaption.AutoSize = true;
            lCurrentCaption.Location = new Point(12, 38);
            lCurrentCaption.Name = "lCurrentCaption";
            lCurrentCaption.Size = new Size(93, 15);
            lCurrentCaption.TabIndex = 2;
            lCurrentCaption.Text = "Текущий статус:";
            // 
            // lCurrent
            // 
            lCurrent.AutoSize = true;
            lCurrent.Font = new Font("Segoe UI", 9F, FontStyle.Bold);
            lCurrent.Location = new Point(120, 38);
            lCurrent.Name = "lCurrent";
            lCurrent.Size = new Size(0, 15);
            lCurrent.TabIndex = 3;
            // 
            // gridHistory
            // 
            gridHistory.AllowEditing = false;
            gridHistory.AllowResizing = C1.Win.FlexGrid.AllowResizingEnum.Columns;
            gridHistory.AllowSorting = C1.Win.FlexGrid.AllowSortingEnum.None;
            gridHistory.Anchor = AnchorStyles.Top | AnchorStyles.Bottom | AnchorStyles.Left | AnchorStyles.Right;
            gridHistory.Location = new Point(12, 64);
            gridHistory.Name = "gridHistory";
            gridHistory.Rows.DefaultSize = 22;
            gridHistory.SelectionMode = C1.Win.FlexGrid.SelectionModeEnum.Row;
            gridHistory.Size = new Size(660, 200);
            gridHistory.TabIndex = 4;
            // 
            // lDate
            // 
            lDate.Anchor = AnchorStyles.Bottom | AnchorStyles.Left;
            lDate.AutoSize = true;
            lDate.Location = new Point(12, 279);
            lDate.Name = "lDate";
            lDate.Size = new Size(78, 15);
            lDate.TabIndex = 5;
            lDate.Text = "Дата статуса:";
            // 
            // dtStatus
            // 
            dtStatus.Anchor = AnchorStyles.Bottom | AnchorStyles.Left;
            dtStatus.CustomFormat = "dd.MM.yyyy HH:mm";
            dtStatus.Format = DateTimePickerFormat.Custom;
            dtStatus.Location = new Point(120, 275);
            dtStatus.Name = "dtStatus";
            dtStatus.Size = new Size(140, 23);
            dtStatus.TabIndex = 6;
            // 
            // lReason
            // 
            lReason.Anchor = AnchorStyles.Bottom | AnchorStyles.Left;
            lReason.AutoSize = true;
            lReason.Location = new Point(12, 309);
            lReason.Name = "lReason";
            lReason.Size = new Size(54, 15);
            lReason.TabIndex = 7;
            lReason.Text = "Причина:";
            // 
            // tbReason
            // 
            tbReason.Anchor = AnchorStyles.Bottom | AnchorStyles.Left | AnchorStyles.Right;
            tbReason.Location = new Point(120, 306);
            tbReason.Multiline = true;
            tbReason.Name = "tbReason";
            tbReason.PlaceholderText = "обязательна для «Отклонить»";
            tbReason.Size = new Size(552, 40);
            tbReason.TabIndex = 8;
            // 
            // pnlTransitions
            // 
            pnlTransitions.Anchor = AnchorStyles.Bottom | AnchorStyles.Left | AnchorStyles.Right;
            pnlTransitions.Location = new Point(12, 356);
            pnlTransitions.Name = "pnlTransitions";
            pnlTransitions.Size = new Size(570, 30);
            pnlTransitions.TabIndex = 9;
            pnlTransitions.WrapContents = false;
            // 
            // btnClose
            // 
            btnClose.Anchor = AnchorStyles.Bottom | AnchorStyles.Right;
            btnClose.Location = new Point(597, 359);
            btnClose.Name = "btnClose";
            btnClose.Size = new Size(75, 23);
            btnClose.TabIndex = 10;
            btnClose.Text = "Закрыть";
            btnClose.UseVisualStyleBackColor = true;
            // 
            // SetStatusForm
            // 
            AutoScaleDimensions = new SizeF(7F, 15F);
            AutoScaleMode = AutoScaleMode.Font;
            ClientSize = new Size(684, 394);
            Controls.Add(btnClose);
            Controls.Add(pnlTransitions);
            Controls.Add(tbReason);
            Controls.Add(lReason);
            Controls.Add(dtStatus);
            Controls.Add(lDate);
            Controls.Add(gridHistory);
            Controls.Add(lCurrent);
            Controls.Add(lCurrentCaption);
            Controls.Add(lNumberDate);
            Controls.Add(lDocument);
            MaximizeBox = false;
            MinimizeBox = false;
            MinimumSize = new Size(560, 360);
            Name = "SetStatusForm";
            ShowInTaskbar = false;
            StartPosition = FormStartPosition.CenterParent;
            Text = "Статусы документа";
            ((System.ComponentModel.ISupportInitialize)gridHistory).EndInit();
            ResumeLayout(false);
            PerformLayout();
        }

        #endregion

        private Label lDocument;
        private Label lNumberDate;
        private Label lCurrentCaption;
        private Label lCurrent;
        private C1.Win.FlexGrid.C1FlexGrid gridHistory;
        private Label lDate;
        private DateTimePicker dtStatus;
        private Label lReason;
        private TextBox tbReason;
        private FlowLayoutPanel pnlTransitions;
        private Button btnClose;
    }
}
