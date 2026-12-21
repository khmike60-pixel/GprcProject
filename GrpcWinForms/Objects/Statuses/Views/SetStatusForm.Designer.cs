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
            pnlStatuses = new FlowLayoutPanel();
            lDocument = new C1.Win.Input.C1Label();
            lNumberDate = new C1.Win.Input.C1Label();
            btnCancel = new C1.Win.Input.C1Button();
            btnOk = new C1.Win.Input.C1Button();
            ((System.ComponentModel.ISupportInitialize)lDocument).BeginInit();
            ((System.ComponentModel.ISupportInitialize)lNumberDate).BeginInit();
            ((System.ComponentModel.ISupportInitialize)btnCancel).BeginInit();
            ((System.ComponentModel.ISupportInitialize)btnOk).BeginInit();
            SuspendLayout();
            // 
            // pnlStatuses
            // 
            pnlStatuses.Anchor = AnchorStyles.Top | AnchorStyles.Bottom | AnchorStyles.Left | AnchorStyles.Right;
            pnlStatuses.AutoScroll = true;
            pnlStatuses.FlowDirection = FlowDirection.TopDown;
            pnlStatuses.Location = new Point(8, 35);
            pnlStatuses.Name = "pnlStatuses";
            pnlStatuses.Size = new Size(471, 125);
            pnlStatuses.TabIndex = 0;
            pnlStatuses.WrapContents = false;
            // 
            // lDocument
            // 
            lDocument.AutoSize = true;
            lDocument.Location = new Point(12, 8);
            lDocument.Name = "lDocument";
            lDocument.Size = new Size(106, 21);
            lDocument.TabIndex = 1;
            lDocument.Text = "Заявка на бронь:";
            lDocument.Value = "Заявка на бронь:";
            // 
            // lNumberDate
            // 
            lNumberDate.AutoSize = true;
            lNumberDate.Location = new Point(88, 8);
            lNumberDate.Name = "lNumberDate";
            lNumberDate.Size = new Size(109, 21);
            lNumberDate.TabIndex = 2;
            lNumberDate.Text = "1234 от 15.06.2026";
            // 
            // btnCancel
            // 
            btnCancel.Anchor = AnchorStyles.Bottom | AnchorStyles.Right;
            btnCancel.Location = new Point(393, 170);
            btnCancel.Name = "btnCancel";
            btnCancel.Size = new Size(80, 23);
            btnCancel.TabIndex = 3;
            btnCancel.Text = "Cancel";
            // 
            // btnOk
            // 
            btnOk.Anchor = AnchorStyles.Bottom | AnchorStyles.Right;
            btnOk.Location = new Point(305, 170);
            btnOk.Name = "btnOk";
            btnOk.Size = new Size(80, 23);
            btnOk.TabIndex = 4;
            btnOk.Text = "Ok";
            // 
            // SetStatusForm
            // 
            AutoScaleDimensions = new SizeF(7F, 15F);
            AutoScaleMode = AutoScaleMode.Font;
            ClientSize = new Size(483, 205);
            Controls.Add(btnOk);
            Controls.Add(btnCancel);
            Controls.Add(lNumberDate);
            Controls.Add(lDocument);
            Controls.Add(pnlStatuses);
            MaximizeBox = false;
            MaximumSize = new Size(499, 244);
            MinimizeBox = false;
            MinimumSize = new Size(499, 244);
            Name = "SetStatusForm";
            ShowInTaskbar = false;
            StartPosition = FormStartPosition.CenterParent;
            Text = "Статусы документа";
            ((System.ComponentModel.ISupportInitialize)lDocument).EndInit();
            ((System.ComponentModel.ISupportInitialize)lNumberDate).EndInit();
            ((System.ComponentModel.ISupportInitialize)btnCancel).EndInit();
            ((System.ComponentModel.ISupportInitialize)btnOk).EndInit();
            ResumeLayout(false);
            PerformLayout();
        }

        #endregion

        private FlowLayoutPanel pnlStatuses;
        private C1.Win.Input.C1Label lDocument;
        private C1.Win.Input.C1Label lNumberDate;
        private C1.Win.Input.C1Button btnCancel;
        private C1.Win.Input.C1Button btnOk;
    }
}