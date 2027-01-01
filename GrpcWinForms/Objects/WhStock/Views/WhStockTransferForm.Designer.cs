namespace GrpcWinForms.Objects.WhStock.Views
{
    partial class WhStockTransferForm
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
            lblCurrent = new Label();
            lblDate = new Label();
            dtDate = new DateTimePicker();
            lblDirection = new Label();
            lblNote = new Label();
            btnOk = new Button();
            btnCancel = new Button();
            SuspendLayout();
            // 
            // lblCurrent
            // 
            lblCurrent.Location = new Point(12, 14);
            lblCurrent.Name = "lblCurrent";
            lblCurrent.Size = new Size(416, 18);
            lblCurrent.TabIndex = 0;
            lblCurrent.Text = "Сейчас подтверждены на";
            // 
            // lblDate
            // 
            lblDate.Location = new Point(12, 46);
            lblDate.Name = "lblDate";
            lblDate.Size = new Size(190, 18);
            lblDate.TabIndex = 1;
            lblDate.Text = "Подтвердить на конец дня:";
            // 
            // dtDate
            // 
            dtDate.Format = DateTimePickerFormat.Short;
            dtDate.Location = new Point(208, 42);
            dtDate.Name = "dtDate";
            dtDate.Size = new Size(120, 23);
            dtDate.TabIndex = 2;
            dtDate.ValueChanged += dtDate_ValueChanged;
            // 
            // lblDirection
            // 
            lblDirection.Location = new Point(12, 76);
            lblDirection.Name = "lblDirection";
            lblDirection.Size = new Size(416, 36);
            lblDirection.TabIndex = 3;
            lblDirection.Text = "";
            // 
            // lblNote
            // 
            lblNote.Location = new Point(12, 118);
            lblNote.Name = "lblNote";
            lblNote.Size = new Size(416, 84);
            lblNote.TabIndex = 4;
            lblNote.Text = "Переносятся все склады и места сразу, независимо от отбора в форме. Прежние подтверждённые остатки удаляются, документы и операции остаются.\r\nДокументы с датой не позже этого дня после переноса не изменят текущие остатки.";
            // 
            // btnOk
            // 
            btnOk.Anchor = AnchorStyles.Bottom | AnchorStyles.Right;
            btnOk.DialogResult = DialogResult.OK;
            btnOk.Location = new Point(237, 212);
            btnOk.Name = "btnOk";
            btnOk.Size = new Size(92, 27);
            btnOk.TabIndex = 5;
            btnOk.Text = "Перенести";
            btnOk.UseVisualStyleBackColor = true;
            // 
            // btnCancel
            // 
            btnCancel.Anchor = AnchorStyles.Bottom | AnchorStyles.Right;
            btnCancel.DialogResult = DialogResult.Cancel;
            btnCancel.Location = new Point(336, 212);
            btnCancel.Name = "btnCancel";
            btnCancel.Size = new Size(92, 27);
            btnCancel.TabIndex = 6;
            btnCancel.Text = "Отмена";
            btnCancel.UseVisualStyleBackColor = true;
            // 
            // WhStockTransferForm
            // 
            AutoScaleDimensions = new SizeF(7F, 15F);
            AutoScaleMode = AutoScaleMode.Font;
            CancelButton = btnCancel;
            ClientSize = new Size(440, 251);
            Controls.Add(btnCancel);
            Controls.Add(btnOk);
            Controls.Add(lblNote);
            Controls.Add(lblDirection);
            Controls.Add(dtDate);
            Controls.Add(lblDate);
            Controls.Add(lblCurrent);
            FormBorderStyle = FormBorderStyle.FixedDialog;
            MaximizeBox = false;
            MinimizeBox = false;
            Name = "WhStockTransferForm";
            ShowInTaskbar = false;
            StartPosition = FormStartPosition.CenterParent;
            Text = "Перенос остатков";
            ResumeLayout(false);
        }

        #endregion

        private Label lblCurrent;
        private Label lblDate;
        private DateTimePicker dtDate;
        private Label lblDirection;
        private Label lblNote;
        private Button btnOk;
        private Button btnCancel;
    }
}
