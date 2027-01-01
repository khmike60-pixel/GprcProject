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
            lReason = new C1.Win.Input.C1Label();
            tbReason = new C1.Win.Input.C1TextBox();
            lHint = new C1.Win.Input.C1Label();
            btnCancel = new C1.Win.Input.C1Button();
            btnOk = new C1.Win.Input.C1Button();
            lDateTimeStatus = new C1.Win.Input.C1Label();
            lDateTimeReal = new C1.Win.Input.C1Label();
            ((System.ComponentModel.ISupportInitialize)lDocument).BeginInit();
            ((System.ComponentModel.ISupportInitialize)lNumberDate).BeginInit();
            ((System.ComponentModel.ISupportInitialize)lReason).BeginInit();
            ((System.ComponentModel.ISupportInitialize)tbReason).BeginInit();
            ((System.ComponentModel.ISupportInitialize)lHint).BeginInit();
            ((System.ComponentModel.ISupportInitialize)btnCancel).BeginInit();
            ((System.ComponentModel.ISupportInitialize)btnOk).BeginInit();
            ((System.ComponentModel.ISupportInitialize)lDateTimeStatus).BeginInit();
            ((System.ComponentModel.ISupportInitialize)lDateTimeReal).BeginInit();
            SuspendLayout();
            // 
            // pnlStatuses
            // 
            pnlStatuses.Anchor = AnchorStyles.Top | AnchorStyles.Bottom | AnchorStyles.Left | AnchorStyles.Right;
            pnlStatuses.AutoScroll = true;
            pnlStatuses.FlowDirection = FlowDirection.TopDown;
            pnlStatuses.Location = new Point(8, 59);
            pnlStatuses.Name = "pnlStatuses";
            pnlStatuses.Size = new Size(471, 140);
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
            lNumberDate.Font = new Font("Segoe UI", 9F, FontStyle.Bold);
            lNumberDate.Location = new Point(124, 8);
            lNumberDate.Name = "lNumberDate";
            lNumberDate.Size = new Size(121, 21);
            lNumberDate.TabIndex = 2;
            lNumberDate.Text = "1234 от 15.06.2026";
            // 
            // lReason
            // 
            lReason.Anchor = AnchorStyles.Bottom | AnchorStyles.Left;
            lReason.AutoSize = true;
            lReason.Location = new Point(12, 208);
            lReason.Name = "lReason";
            lReason.Size = new Size(66, 21);
            lReason.TabIndex = 5;
            lReason.Text = "Причина:";
            lReason.Value = "Причина:";
            // 
            // tbReason
            // 
            tbReason.Anchor = AnchorStyles.Bottom | AnchorStyles.Left | AnchorStyles.Right;
            tbReason.Location = new Point(76, 205);
            tbReason.Name = "tbReason";
            tbReason.Size = new Size(397, 23);
            tbReason.TabIndex = 6;
            // 
            // lHint
            // 
            lHint.Anchor = AnchorStyles.Bottom | AnchorStyles.Left | AnchorStyles.Right;
            lHint.Location = new Point(12, 239);
            lHint.Name = "lHint";
            lHint.Size = new Size(285, 21);
            lHint.Styles.Default.ForeColor = SystemColors.GrayText;
            lHint.TabIndex = 7;
            // 
            // btnCancel
            // 
            btnCancel.Anchor = AnchorStyles.Bottom | AnchorStyles.Right;
            btnCancel.Location = new Point(393, 238);
            btnCancel.Name = "btnCancel";
            btnCancel.Size = new Size(80, 23);
            btnCancel.TabIndex = 3;
            btnCancel.Text = "Cancel";
            // 
            // btnOk
            // 
            btnOk.Anchor = AnchorStyles.Bottom | AnchorStyles.Right;
            btnOk.Location = new Point(305, 238);
            btnOk.Name = "btnOk";
            btnOk.Size = new Size(80, 23);
            btnOk.TabIndex = 4;
            btnOk.Text = "Ok";
            // 
            // lDateTimeStatus
            // 
            lDateTimeStatus.AutoSize = true;
            lDateTimeStatus.Location = new Point(220, 32);
            lDateTimeStatus.Name = "lDateTimeStatus";
            lDateTimeStatus.Size = new Size(81, 21);
            lDateTimeStatus.TabIndex = 8;
            lDateTimeStatus.Text = "Дата статуса";
            // 
            // lDateTimeReal
            // 
            lDateTimeReal.AutoSize = true;
            lDateTimeReal.Location = new Point(346, 32);
            lDateTimeReal.Name = "lDateTimeReal";
            lDateTimeReal.Size = new Size(97, 21);
            lDateTimeReal.TabIndex = 9;
            lDateTimeReal.Text = "Дата установки";
            // 
            // SetStatusForm
            // 
            AutoScaleDimensions = new SizeF(7F, 15F);
            AutoScaleMode = AutoScaleMode.Font;
            ClientSize = new Size(483, 273);
            Controls.Add(lDateTimeReal);
            Controls.Add(lDateTimeStatus);
            Controls.Add(btnOk);
            Controls.Add(btnCancel);
            Controls.Add(tbReason);
            Controls.Add(lHint);
            Controls.Add(lReason);
            Controls.Add(lNumberDate);
            Controls.Add(lDocument);
            Controls.Add(pnlStatuses);
            FormBorderStyle = FormBorderStyle.FixedDialog;
            MaximizeBox = false;
            MinimizeBox = false;
            Name = "SetStatusForm";
            ShowInTaskbar = false;
            StartPosition = FormStartPosition.CenterParent;
            Text = "Статусы документа";
            ((System.ComponentModel.ISupportInitialize)lDocument).EndInit();
            ((System.ComponentModel.ISupportInitialize)lNumberDate).EndInit();
            ((System.ComponentModel.ISupportInitialize)lReason).EndInit();
            ((System.ComponentModel.ISupportInitialize)tbReason).EndInit();
            ((System.ComponentModel.ISupportInitialize)lHint).EndInit();
            ((System.ComponentModel.ISupportInitialize)btnCancel).EndInit();
            ((System.ComponentModel.ISupportInitialize)btnOk).EndInit();
            ((System.ComponentModel.ISupportInitialize)lDateTimeStatus).EndInit();
            ((System.ComponentModel.ISupportInitialize)lDateTimeReal).EndInit();
            ResumeLayout(false);
            PerformLayout();
        }

        #endregion

        private FlowLayoutPanel pnlStatuses;
        private C1.Win.Input.C1Label lDocument;
        private C1.Win.Input.C1Label lNumberDate;
        private C1.Win.Input.C1Label lReason;
        private C1.Win.Input.C1TextBox tbReason;
        private C1.Win.Input.C1Label lHint;
        private C1.Win.Input.C1Button btnCancel;
        private C1.Win.Input.C1Button btnOk;
        private C1.Win.Input.C1Label lDateTimeStatus;
        private C1.Win.Input.C1Label lDateTimeReal;
    }
}
