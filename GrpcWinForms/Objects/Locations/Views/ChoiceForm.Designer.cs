namespace GrpcWinForms.Objects.Locations.Views
{
    partial class ChoiceForm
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
            lPrompt = new Label();
            lbItems = new ListBox();
            btnOk = new Button();
            btnCancel = new Button();
            SuspendLayout();
            // 
            // lPrompt
            // 
            lPrompt.Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right;
            lPrompt.Location = new Point(12, 9);
            lPrompt.Name = "lPrompt";
            lPrompt.Size = new Size(440, 36);
            lPrompt.TabIndex = 0;
            lPrompt.Text = "Выберите:";
            // 
            // lbItems
            // 
            lbItems.Anchor = AnchorStyles.Top | AnchorStyles.Bottom | AnchorStyles.Left | AnchorStyles.Right;
            lbItems.FormattingEnabled = true;
            lbItems.IntegralHeight = false;
            lbItems.ItemHeight = 15;
            lbItems.Location = new Point(12, 48);
            lbItems.Name = "lbItems";
            lbItems.Size = new Size(440, 250);
            lbItems.TabIndex = 1;
            // 
            // btnOk
            // 
            btnOk.Anchor = AnchorStyles.Bottom | AnchorStyles.Right;
            btnOk.Location = new Point(296, 308);
            btnOk.Name = "btnOk";
            btnOk.Size = new Size(75, 25);
            btnOk.TabIndex = 2;
            btnOk.Text = "OK";
            btnOk.UseVisualStyleBackColor = true;
            btnOk.Click += btnOk_Click;
            // 
            // btnCancel
            // 
            btnCancel.Anchor = AnchorStyles.Bottom | AnchorStyles.Right;
            btnCancel.DialogResult = DialogResult.Cancel;
            btnCancel.Location = new Point(377, 308);
            btnCancel.Name = "btnCancel";
            btnCancel.Size = new Size(75, 25);
            btnCancel.TabIndex = 3;
            btnCancel.Text = "Отмена";
            btnCancel.UseVisualStyleBackColor = true;
            // 
            // ChoiceForm
            // 
            AcceptButton = btnOk;
            AutoScaleDimensions = new SizeF(7F, 15F);
            AutoScaleMode = AutoScaleMode.Font;
            CancelButton = btnCancel;
            ClientSize = new Size(464, 345);
            Controls.Add(btnCancel);
            Controls.Add(btnOk);
            Controls.Add(lbItems);
            Controls.Add(lPrompt);
            MaximizeBox = false;
            MinimizeBox = false;
            MinimumSize = new Size(320, 240);
            Name = "ChoiceForm";
            ShowInTaskbar = false;
            StartPosition = FormStartPosition.CenterParent;
            Text = "Выбор";
            ResumeLayout(false);
        }

        #endregion

        private Label lPrompt;
        private ListBox lbItems;
        private Button btnOk;
        private Button btnCancel;
    }
}
