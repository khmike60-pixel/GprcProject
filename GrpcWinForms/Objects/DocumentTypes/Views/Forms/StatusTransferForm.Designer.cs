namespace GrpcWinForms.Objects.DocumentTypes.Views.Forms
{
    partial class StatusTransferForm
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
            lblSource = new Label();
            tvTypes = new CheckTree();
            chkNames = new CheckBox();
            lblCount = new Label();
            btnOk = new Button();
            btnCancel = new Button();
            SuspendLayout();
            // 
            // lblSource
            // 
            lblSource.Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right;
            lblSource.AutoEllipsis = true;
            lblSource.Location = new Point(12, 12);
            lblSource.Name = "lblSource";
            lblSource.Size = new Size(460, 18);
            lblSource.TabIndex = 0;
            lblSource.Text = "Из типа:";
            // 
            // tvTypes
            // 
            tvTypes.Anchor = AnchorStyles.Top | AnchorStyles.Bottom | AnchorStyles.Left | AnchorStyles.Right;
            tvTypes.CheckBoxes = true;
            tvTypes.HideSelection = false;
            tvTypes.Location = new Point(12, 36);
            tvTypes.Name = "tvTypes";
            tvTypes.Size = new Size(460, 340);
            tvTypes.TabIndex = 1;
            tvTypes.BeforeCheck += tvTypes_BeforeCheck;
            tvTypes.AfterCheck += tvTypes_AfterCheck;
            // 
            // chkNames
            // 
            chkNames.Anchor = AnchorStyles.Bottom | AnchorStyles.Left;
            chkNames.AutoSize = true;
            chkNames.Location = new Point(12, 386);
            chkNames.Name = "chkNames";
            chkNames.Size = new Size(200, 19);
            chkNames.TabIndex = 2;
            chkNames.Text = "Переносить названия статусов";
            chkNames.UseVisualStyleBackColor = true;
            // 
            // lblCount
            // 
            lblCount.Anchor = AnchorStyles.Bottom | AnchorStyles.Left;
            lblCount.AutoSize = true;
            lblCount.Location = new Point(12, 420);
            lblCount.Name = "lblCount";
            lblCount.Size = new Size(110, 15);
            lblCount.TabIndex = 3;
            lblCount.Text = "Отмечено типов: 0";
            // 
            // btnOk
            // 
            btnOk.Anchor = AnchorStyles.Bottom | AnchorStyles.Right;
            btnOk.Location = new Point(281, 414);
            btnOk.Name = "btnOk";
            btnOk.Size = new Size(92, 27);
            btnOk.TabIndex = 4;
            btnOk.Text = "Перенести";
            btnOk.UseVisualStyleBackColor = true;
            btnOk.Click += btnOk_Click;
            // 
            // btnCancel
            // 
            btnCancel.Anchor = AnchorStyles.Bottom | AnchorStyles.Right;
            btnCancel.DialogResult = DialogResult.Cancel;
            btnCancel.Location = new Point(380, 414);
            btnCancel.Name = "btnCancel";
            btnCancel.Size = new Size(92, 27);
            btnCancel.TabIndex = 5;
            btnCancel.Text = "Отмена";
            btnCancel.UseVisualStyleBackColor = true;
            // 
            // StatusTransferForm
            // 
            AcceptButton = btnOk;
            AutoScaleDimensions = new SizeF(7F, 15F);
            AutoScaleMode = AutoScaleMode.Font;
            CancelButton = btnCancel;
            ClientSize = new Size(484, 451);
            Controls.Add(btnCancel);
            Controls.Add(btnOk);
            Controls.Add(lblCount);
            Controls.Add(chkNames);
            Controls.Add(tvTypes);
            Controls.Add(lblSource);
            MinimizeBox = false;
            MinimumSize = new Size(420, 320);
            Name = "StatusTransferForm";
            ShowInTaskbar = false;
            StartPosition = FormStartPosition.CenterParent;
            Text = "Перенос статусов";
            ResumeLayout(false);
            PerformLayout();
        }

        #endregion

        private Label lblSource;
        private CheckTree tvTypes;
        private CheckBox chkNames;
        private Label lblCount;
        private Button btnOk;
        private Button btnCancel;
    }
}
