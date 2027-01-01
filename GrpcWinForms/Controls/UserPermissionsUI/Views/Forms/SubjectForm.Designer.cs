namespace GrpcWinForms.Controls.UserPermissionsUI.Views.Forms
{
    partial class SubjectForm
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
            lblUser = new Label();
            sbUser = new SmartLib.Base.SmartBox.SmartBox(components);
            lblLocation = new Label();
            tbLocation = new GrpcWinForms.Controls.TreeBox.TreeBox(components);
            lblCompany = new Label();
            sbCompany = new SmartLib.Base.SmartBox.SmartBox(components);
            cbAdmin = new CheckBox();
            lblHint = new Label();
            btnOk = new Button();
            btnCancel = new Button();
            ((System.ComponentModel.ISupportInitialize)sbUser).BeginInit();
            ((System.ComponentModel.ISupportInitialize)tbLocation).BeginInit();
            ((System.ComponentModel.ISupportInitialize)sbCompany).BeginInit();
            SuspendLayout();
            // 
            // lblUser
            // 
            lblUser.AutoSize = true;
            lblUser.Location = new Point(12, 19);
            lblUser.Name = "lblUser";
            lblUser.Size = new Size(110, 15);
            lblUser.TabIndex = 0;
            lblUser.Text = "Пользователь";
            // 
            // sbUser
            // 
            sbUser.Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right;
            sbUser.Location = new Point(150, 15);
            sbUser.Name = "sbUser";
            sbUser.Placeholder = "";
            sbUser.Size = new Size(400, 23);
            sbUser.TabIndex = 1;
            sbUser.Value = "";
            // 
            // lblLocation
            // 
            lblLocation.AutoSize = true;
            lblLocation.Location = new Point(12, 53);
            lblLocation.Name = "lblLocation";
            lblLocation.Size = new Size(110, 15);
            lblLocation.TabIndex = 0;
            lblLocation.Text = "Склад";
            // 
            // tbLocation
            // 
            tbLocation.ButtonsSettings.CustomButton.Icon = new C1.Framework.C1BitmapIcon(null, new Size(16, 16), Color.Transparent, Properties.Resources.icons8_multiply_16);
            tbLocation.ButtonsSettings.CustomButton.Visible = true;
            tbLocation.Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right;
            tbLocation.Location = new Point(150, 49);
            tbLocation.Name = "tbLocation";
            tbLocation.Placeholder = "любой склад";
            tbLocation.Size = new Size(400, 23);
            tbLocation.TabIndex = 2;
            tbLocation.Value = "";
            tbLocation.CustomButtonClick += tbLocation_CustomButtonClick;
            // 
            // lblCompany
            // 
            lblCompany.AutoSize = true;
            lblCompany.Location = new Point(12, 87);
            lblCompany.Name = "lblCompany";
            lblCompany.Size = new Size(110, 15);
            lblCompany.TabIndex = 0;
            lblCompany.Text = "Своя организация";
            // 
            // sbCompany
            // 
            sbCompany.Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right;
            sbCompany.Location = new Point(150, 83);
            sbCompany.Name = "sbCompany";
            sbCompany.Placeholder = "любая организация";
            sbCompany.Size = new Size(400, 23);
            sbCompany.TabIndex = 3;
            sbCompany.Value = "";
            // 
            // cbAdmin
            // 
            cbAdmin.AutoSize = true;
            cbAdmin.Location = new Point(150, 119);
            cbAdmin.Name = "cbAdmin";
            cbAdmin.Size = new Size(280, 19);
            cbAdmin.TabIndex = 4;
            cbAdmin.Text = "Администратор: права не проверяются";
            cbAdmin.UseVisualStyleBackColor = true;
            // 
            // lblHint
            // 
            lblHint.Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right;
            lblHint.ForeColor = SystemColors.GrayText;
            lblHint.Location = new Point(150, 146);
            lblHint.Name = "lblHint";
            lblHint.Size = new Size(400, 50);
            lblHint.TabIndex = 0;
            lblHint.Text = "Вместо склада можно указать город, регион или страну: права действуют на все склады внутри. Права администратора ограничены указанными складом и организацией.";
            // 
            // btnOk
            // 
            btnOk.Anchor = AnchorStyles.Bottom | AnchorStyles.Right;
            btnOk.Location = new Point(394, 209);
            btnOk.Name = "btnOk";
            btnOk.Size = new Size(75, 26);
            btnOk.TabIndex = 5;
            btnOk.Text = "OK";
            btnOk.UseVisualStyleBackColor = true;
            btnOk.Click += btnOk_Click;
            // 
            // btnCancel
            // 
            btnCancel.Anchor = AnchorStyles.Bottom | AnchorStyles.Right;
            btnCancel.DialogResult = DialogResult.Cancel;
            btnCancel.Location = new Point(475, 209);
            btnCancel.Name = "btnCancel";
            btnCancel.Size = new Size(75, 26);
            btnCancel.TabIndex = 6;
            btnCancel.Text = "Отмена";
            btnCancel.UseVisualStyleBackColor = true;
            // 
            // SubjectForm
            // 
            AutoScaleDimensions = new SizeF(7F, 15F);
            AutoScaleMode = AutoScaleMode.Font;
            CancelButton = btnCancel;
            ClientSize = new Size(564, 247);
            Controls.Add(btnCancel);
            Controls.Add(btnOk);
            Controls.Add(lblHint);
            Controls.Add(cbAdmin);
            Controls.Add(sbCompany);
            Controls.Add(lblCompany);
            Controls.Add(tbLocation);
            Controls.Add(lblLocation);
            Controls.Add(sbUser);
            Controls.Add(lblUser);
            MaximizeBox = false;
            MinimizeBox = false;
            MinimumSize = new Size(480, 286);
            Name = "SubjectForm";
            ShowInTaskbar = false;
            StartPosition = FormStartPosition.CenterParent;
            Text = "Субъект прав";
            Load += SubjectForm_Load;
            ((System.ComponentModel.ISupportInitialize)sbUser).EndInit();
            ((System.ComponentModel.ISupportInitialize)tbLocation).EndInit();
            ((System.ComponentModel.ISupportInitialize)sbCompany).EndInit();
            ResumeLayout(false);
            PerformLayout();
        }

        #endregion

        private Label lblUser;
        private SmartLib.Base.SmartBox.SmartBox sbUser;
        private Label lblLocation;
        private GrpcWinForms.Controls.TreeBox.TreeBox tbLocation;
        private Label lblCompany;
        private SmartLib.Base.SmartBox.SmartBox sbCompany;
        private CheckBox cbAdmin;
        private Label lblHint;
        private Button btnOk;
        private Button btnCancel;
    }
}
