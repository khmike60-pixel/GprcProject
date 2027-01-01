namespace GrpcWinForms.Objects.Contragents.Forms
{
    partial class ContragentForm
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
            entityControl = new EntityControl();
            personControl = new PersonControl();
            unknowControl = new UnknowControl();
            panelButtons = new Panel();
            btnOk = new Button();
            btnCancel = new Button();
            panelButtons.SuspendLayout();
            SuspendLayout();
            // 
            // entityControl
            // 
            entityControl.Dock = DockStyle.Fill;
            entityControl.Location = new Point(0, 0);
            entityControl.MinimumSize = new Size(554, 531);
            entityControl.Name = "entityControl";
            entityControl.Size = new Size(554, 531);
            entityControl.TabIndex = 0;
            // 
            // personControl
            // 
            personControl.AutoScroll = true;
            personControl.AutoScrollMinSize = new Size(494, 499);
            personControl.Dock = DockStyle.Fill;
            personControl.Location = new Point(0, 0);
            personControl.MinimumSize = new Size(494, 531);
            personControl.Name = "personControl";
            personControl.Size = new Size(554, 531);
            personControl.TabIndex = 1;
            // 
            // unknowControl
            // 
            unknowControl.Dock = DockStyle.Fill;
            unknowControl.Location = new Point(0, 0);
            unknowControl.Name = "unknowControl";
            unknowControl.Size = new Size(554, 531);
            unknowControl.TabIndex = 3;
            // 
            // panelButtons
            // 
            panelButtons.Controls.Add(btnOk);
            panelButtons.Controls.Add(btnCancel);
            panelButtons.Dock = DockStyle.Bottom;
            panelButtons.Location = new Point(0, 531);
            panelButtons.Name = "panelButtons";
            panelButtons.Size = new Size(554, 40);
            panelButtons.TabIndex = 2;
            // 
            // btnOk
            // 
            btnOk.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            btnOk.Location = new Point(381, 8);
            btnOk.Name = "btnOk";
            btnOk.Size = new Size(80, 25);
            btnOk.TabIndex = 0;
            btnOk.Text = "OK";
            btnOk.UseVisualStyleBackColor = true;
            // 
            // btnCancel
            // 
            btnCancel.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            btnCancel.DialogResult = DialogResult.Cancel;
            btnCancel.Location = new Point(467, 8);
            btnCancel.Name = "btnCancel";
            btnCancel.Size = new Size(80, 25);
            btnCancel.TabIndex = 1;
            btnCancel.Text = "Отмена";
            btnCancel.UseVisualStyleBackColor = true;
            // 
            // ContragentForm
            // 
            AutoScaleDimensions = new SizeF(7F, 15F);
            AutoScaleMode = AutoScaleMode.Font;
            CancelButton = btnCancel;
            ClientSize = new Size(554, 571);
            Controls.Add(entityControl);
            Controls.Add(personControl);
            Controls.Add(unknowControl);
            Controls.Add(panelButtons);
            MaximizeBox = false;
            MinimizeBox = false;
            MinimumSize = new Size(570, 582);
            Name = "ContragentForm";
            ShowInTaskbar = false;
            StartPosition = FormStartPosition.CenterParent;
            Text = "Контрагент";
            panelButtons.ResumeLayout(false);
            ResumeLayout(false);
        }

        #endregion

        private EntityControl entityControl;
        private PersonControl personControl;
        private UnknowControl unknowControl;
        private Panel panelButtons;
        private Button btnOk;
        private Button btnCancel;
    }
}
