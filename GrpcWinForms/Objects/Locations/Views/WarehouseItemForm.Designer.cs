namespace GrpcWinForms.Objects.Locations.Views
{
    partial class WarehouseItemForm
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
            lParent = new Label();
            txtParent = new TextBox();
            lName = new Label();
            txtName = new TextBox();
            lCode = new Label();
            txtCode = new TextBox();
            lCodeHint = new Label();
            btnOk = new Button();
            btnCancel = new Button();
            SuspendLayout();
            //
            // lParent
            //
            lParent.AutoSize = true;
            lParent.Location = new Point(12, 15);
            lParent.Name = "lParent";
            lParent.Size = new Size(46, 15);
            lParent.TabIndex = 0;
            lParent.Text = "Входит в:";
            //
            // txtParent
            //
            txtParent.Location = new Point(110, 12);
            txtParent.Name = "txtParent";
            txtParent.ReadOnly = true;
            txtParent.Size = new Size(342, 23);
            txtParent.TabIndex = 1;
            txtParent.TabStop = false;
            //
            // lName
            //
            lName.AutoSize = true;
            lName.Location = new Point(12, 44);
            lName.Name = "lName";
            lName.Size = new Size(90, 15);
            lName.TabIndex = 2;
            lName.Text = "Наименование:";
            //
            // txtName
            //
            txtName.Location = new Point(110, 41);
            txtName.MaxLength = 250;
            txtName.Name = "txtName";
            txtName.Size = new Size(342, 23);
            txtName.TabIndex = 3;
            //
            // lCode
            //
            lCode.AutoSize = true;
            lCode.Location = new Point(12, 73);
            lCode.Name = "lCode";
            lCode.Size = new Size(85, 15);
            lCode.TabIndex = 4;
            lCode.Text = "Краткое обозн.:";
            //
            // txtCode
            //
            txtCode.CharacterCasing = CharacterCasing.Upper;
            txtCode.Location = new Point(110, 70);
            txtCode.MaxLength = 2;
            txtCode.Name = "txtCode";
            txtCode.Size = new Size(50, 23);
            txtCode.TabIndex = 5;
            //
            // lCodeHint
            //
            lCodeHint.AutoSize = true;
            lCodeHint.ForeColor = SystemColors.GrayText;
            lCodeHint.Location = new Point(166, 73);
            lCodeHint.Name = "lCodeHint";
            lCodeHint.Size = new Size(200, 15);
            lCodeHint.TabIndex = 6;
            lCodeHint.Text = "1–2 символа: латинские буквы и цифры";
            //
            // btnOk
            //
            btnOk.Location = new Point(296, 108);
            btnOk.Name = "btnOk";
            btnOk.Size = new Size(75, 25);
            btnOk.TabIndex = 7;
            btnOk.Text = "OK";
            btnOk.UseVisualStyleBackColor = true;
            btnOk.Click += btnOk_Click;
            //
            // btnCancel
            //
            btnCancel.DialogResult = DialogResult.Cancel;
            btnCancel.Location = new Point(377, 108);
            btnCancel.Name = "btnCancel";
            btnCancel.Size = new Size(75, 25);
            btnCancel.TabIndex = 8;
            btnCancel.Text = "Отмена";
            btnCancel.UseVisualStyleBackColor = true;
            //
            // WarehouseItemForm
            //
            AcceptButton = btnOk;
            AutoScaleDimensions = new SizeF(7F, 15F);
            AutoScaleMode = AutoScaleMode.Font;
            CancelButton = btnCancel;
            ClientSize = new Size(464, 145);
            Controls.Add(btnCancel);
            Controls.Add(btnOk);
            Controls.Add(lCodeHint);
            Controls.Add(txtCode);
            Controls.Add(lCode);
            Controls.Add(txtName);
            Controls.Add(lName);
            Controls.Add(txtParent);
            Controls.Add(lParent);
            FormBorderStyle = FormBorderStyle.FixedDialog;
            MaximizeBox = false;
            MinimizeBox = false;
            Name = "WarehouseItemForm";
            ShowInTaskbar = false;
            StartPosition = FormStartPosition.CenterParent;
            Text = "Склад";
            ResumeLayout(false);
            PerformLayout();
        }

        #endregion

        private Label lParent;
        private TextBox txtParent;
        private Label lName;
        private TextBox txtName;
        private Label lCode;
        private TextBox txtCode;
        private Label lCodeHint;
        private Button btnOk;
        private Button btnCancel;
    }
}
