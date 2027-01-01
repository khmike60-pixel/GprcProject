namespace GrpcWinForms.Objects.SalePurchaseTypes.Forms
{
    partial class SalePurchaseRateForm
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
            lblDate = new Label();
            dtDate = new C1.Win.Calendar.C1DateEdit();
            gridLines = new SmartLib.SmartGrid(components);
            lblSalaryRate = new Label();
            numSalaryRate = new C1.Win.Input.C1NumericEdit();
            lblBankRes = new Label();
            numBankRes = new C1.Win.Input.C1NumericEdit();
            lblBankNonres = new Label();
            numBankNonres = new C1.Win.Input.C1NumericEdit();
            lblCashBank = new Label();
            numCashBank = new C1.Win.Input.C1NumericEdit();
            lblVat = new Label();
            numVat = new C1.Win.Input.C1NumericEdit();
            lblOnCost = new Label();
            numOnCost = new C1.Win.Input.C1NumericEdit();
            lblMaxProfit = new Label();
            numMaxProfit = new C1.Win.Input.C1NumericEdit();
            lblComment = new Label();
            txtComment = new C1.Win.Input.C1TextBox();
            btnOk = new C1.Win.Input.C1Button();
            btnCancel = new C1.Win.Input.C1Button();
            ((System.ComponentModel.ISupportInitialize)dtDate).BeginInit();
            ((System.ComponentModel.ISupportInitialize)gridLines).BeginInit();
            ((System.ComponentModel.ISupportInitialize)numSalaryRate).BeginInit();
            ((System.ComponentModel.ISupportInitialize)numBankRes).BeginInit();
            ((System.ComponentModel.ISupportInitialize)numBankNonres).BeginInit();
            ((System.ComponentModel.ISupportInitialize)numCashBank).BeginInit();
            ((System.ComponentModel.ISupportInitialize)numVat).BeginInit();
            ((System.ComponentModel.ISupportInitialize)numOnCost).BeginInit();
            ((System.ComponentModel.ISupportInitialize)numMaxProfit).BeginInit();
            ((System.ComponentModel.ISupportInitialize)txtComment).BeginInit();
            ((System.ComponentModel.ISupportInitialize)btnOk).BeginInit();
            ((System.ComponentModel.ISupportInitialize)btnCancel).BeginInit();
            SuspendLayout();
            // 
            // lblDate
            // 
            lblDate.AutoSize = true;
            lblDate.Location = new Point(12, 16);
            lblDate.Name = "lblDate";
            lblDate.Size = new Size(35, 15);
            lblDate.TabIndex = 0;
            lblDate.Text = "Дата:";
            // 
            // dtDate
            // 
            dtDate.ButtonsSettings.UpDownButton.Visible = false;
            dtDate.FormatType = C1.Win.Input.FormatType.ShortDate;
            dtDate.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            dtDate.Location = new Point(318, 12);
            dtDate.Name = "dtDate";
            dtDate.Size = new Size(100, 23);
            dtDate.TabIndex = 1;
            // 
            // gridLines
            // 
            gridLines.Anchor = AnchorStyles.Top | AnchorStyles.Bottom | AnchorStyles.Left | AnchorStyles.Right;
            gridLines.AutoGenerateColumns = false;
            gridLines.Location = new Point(12, 45);
            gridLines.Name = "gridLines";
            gridLines.Size = new Size(406, 130);
            gridLines.TabIndex = 2;
            // 
            // lblSalaryRate
            // 
            lblSalaryRate.AutoSize = true;
            lblSalaryRate.Anchor = AnchorStyles.Bottom | AnchorStyles.Left;
            lblSalaryRate.Location = new Point(12, 189);
            lblSalaryRate.Name = "lblSalaryRate";
            lblSalaryRate.Size = new Size(180, 15);
            lblSalaryRate.TabIndex = 3;
            lblSalaryRate.Text = "Курс выдачи:";
            // 
            // numSalaryRate
            // 
            numSalaryRate.Anchor = AnchorStyles.Bottom | AnchorStyles.Right;
            numSalaryRate.ButtonsSettings.UpDownButton.Visible = false;
            numSalaryRate.CustomFormat = "N2";
            numSalaryRate.EmptyAsNull = true;
            numSalaryRate.FormatType = C1.Win.Input.FormatType.CustomFormat;
            numSalaryRate.Location = new Point(318, 185);
            numSalaryRate.Name = "numSalaryRate";
            numSalaryRate.Size = new Size(100, 23);
            numSalaryRate.TabIndex = 4;
            numSalaryRate.TextAlign = HorizontalAlignment.Right;
            // 
            // lblBankRes
            // 
            lblBankRes.AutoSize = true;
            lblBankRes.Anchor = AnchorStyles.Bottom | AnchorStyles.Left;
            lblBankRes.Location = new Point(12, 218);
            lblBankRes.Name = "lblBankRes";
            lblBankRes.Size = new Size(180, 15);
            lblBankRes.TabIndex = 5;
            lblBankRes.Text = "Безнал. в нал., резидент (%):";
            // 
            // numBankRes
            // 
            numBankRes.Anchor = AnchorStyles.Bottom | AnchorStyles.Right;
            numBankRes.ButtonsSettings.UpDownButton.Visible = false;
            numBankRes.CustomFormat = "N2";
            numBankRes.EmptyAsNull = true;
            numBankRes.FormatType = C1.Win.Input.FormatType.CustomFormat;
            numBankRes.Location = new Point(318, 214);
            numBankRes.Name = "numBankRes";
            numBankRes.Size = new Size(100, 23);
            numBankRes.TabIndex = 6;
            numBankRes.TextAlign = HorizontalAlignment.Right;
            // 
            // lblBankNonres
            // 
            lblBankNonres.AutoSize = true;
            lblBankNonres.Anchor = AnchorStyles.Bottom | AnchorStyles.Left;
            lblBankNonres.Location = new Point(12, 247);
            lblBankNonres.Name = "lblBankNonres";
            lblBankNonres.Size = new Size(180, 15);
            lblBankNonres.TabIndex = 7;
            lblBankNonres.Text = "Безнал. в нал., нерезидент (%):";
            // 
            // numBankNonres
            // 
            numBankNonres.Anchor = AnchorStyles.Bottom | AnchorStyles.Right;
            numBankNonres.ButtonsSettings.UpDownButton.Visible = false;
            numBankNonres.CustomFormat = "N2";
            numBankNonres.EmptyAsNull = true;
            numBankNonres.FormatType = C1.Win.Input.FormatType.CustomFormat;
            numBankNonres.Location = new Point(318, 243);
            numBankNonres.Name = "numBankNonres";
            numBankNonres.Size = new Size(100, 23);
            numBankNonres.TabIndex = 8;
            numBankNonres.TextAlign = HorizontalAlignment.Right;
            // 
            // lblCashBank
            // 
            lblCashBank.AutoSize = true;
            lblCashBank.Anchor = AnchorStyles.Bottom | AnchorStyles.Left;
            lblCashBank.Location = new Point(12, 276);
            lblCashBank.Name = "lblCashBank";
            lblCashBank.Size = new Size(180, 15);
            lblCashBank.TabIndex = 9;
            lblCashBank.Text = "Нал. в безнал. (%):";
            // 
            // numCashBank
            // 
            numCashBank.Anchor = AnchorStyles.Bottom | AnchorStyles.Right;
            numCashBank.ButtonsSettings.UpDownButton.Visible = false;
            numCashBank.CustomFormat = "N2";
            numCashBank.EmptyAsNull = true;
            numCashBank.FormatType = C1.Win.Input.FormatType.CustomFormat;
            numCashBank.Location = new Point(318, 272);
            numCashBank.Name = "numCashBank";
            numCashBank.Size = new Size(100, 23);
            numCashBank.TabIndex = 10;
            numCashBank.TextAlign = HorizontalAlignment.Right;
            // 
            // lblVat
            // 
            lblVat.AutoSize = true;
            lblVat.Anchor = AnchorStyles.Bottom | AnchorStyles.Left;
            lblVat.Location = new Point(12, 305);
            lblVat.Name = "lblVat";
            lblVat.Size = new Size(180, 15);
            lblVat.TabIndex = 11;
            lblVat.Text = "НДС (%):";
            // 
            // numVat
            // 
            numVat.Anchor = AnchorStyles.Bottom | AnchorStyles.Right;
            numVat.ButtonsSettings.UpDownButton.Visible = false;
            numVat.CustomFormat = "N2";
            numVat.EmptyAsNull = true;
            numVat.FormatType = C1.Win.Input.FormatType.CustomFormat;
            numVat.Location = new Point(318, 301);
            numVat.Name = "numVat";
            numVat.Size = new Size(100, 23);
            numVat.TabIndex = 12;
            numVat.TextAlign = HorizontalAlignment.Right;
            // 
            // lblOnCost
            // 
            lblOnCost.AutoSize = true;
            lblOnCost.Anchor = AnchorStyles.Bottom | AnchorStyles.Left;
            lblOnCost.Location = new Point(12, 334);
            lblOnCost.Name = "lblOnCost";
            lblOnCost.Size = new Size(180, 15);
            lblOnCost.TabIndex = 13;
            lblOnCost.Text = "Накладные расходы (%):";
            // 
            // numOnCost
            // 
            numOnCost.Anchor = AnchorStyles.Bottom | AnchorStyles.Right;
            numOnCost.ButtonsSettings.UpDownButton.Visible = false;
            numOnCost.CustomFormat = "N2";
            numOnCost.EmptyAsNull = true;
            numOnCost.FormatType = C1.Win.Input.FormatType.CustomFormat;
            numOnCost.Location = new Point(318, 330);
            numOnCost.Name = "numOnCost";
            numOnCost.Size = new Size(100, 23);
            numOnCost.TabIndex = 14;
            numOnCost.TextAlign = HorizontalAlignment.Right;
            // 
            // lblMaxProfit
            // 
            lblMaxProfit.AutoSize = true;
            lblMaxProfit.Anchor = AnchorStyles.Bottom | AnchorStyles.Left;
            lblMaxProfit.Location = new Point(12, 363);
            lblMaxProfit.Name = "lblMaxProfit";
            lblMaxProfit.Size = new Size(180, 15);
            lblMaxProfit.TabIndex = 15;
            lblMaxProfit.Text = "Рентабельность (%):";
            // 
            // numMaxProfit
            // 
            numMaxProfit.Anchor = AnchorStyles.Bottom | AnchorStyles.Right;
            numMaxProfit.ButtonsSettings.UpDownButton.Visible = false;
            numMaxProfit.CustomFormat = "N2";
            numMaxProfit.EmptyAsNull = true;
            numMaxProfit.FormatType = C1.Win.Input.FormatType.CustomFormat;
            numMaxProfit.Location = new Point(318, 359);
            numMaxProfit.Name = "numMaxProfit";
            numMaxProfit.Size = new Size(100, 23);
            numMaxProfit.TabIndex = 16;
            numMaxProfit.TextAlign = HorizontalAlignment.Right;
            // 
            // lblComment
            // 
            lblComment.AutoSize = true;
            lblComment.Anchor = AnchorStyles.Bottom | AnchorStyles.Left;
            lblComment.Location = new Point(12, 392);
            lblComment.Name = "lblComment";
            lblComment.Size = new Size(87, 15);
            lblComment.TabIndex = 17;
            lblComment.Text = "Комментарий:";
            // 
            // txtComment
            // 
            txtComment.Anchor = AnchorStyles.Bottom | AnchorStyles.Left | AnchorStyles.Right;
            txtComment.Location = new Point(110, 388);
            txtComment.MaxLength = 255;
            txtComment.Name = "txtComment";
            txtComment.Size = new Size(308, 23);
            txtComment.TabIndex = 18;
            // 
            // btnOk
            // 
            btnOk.Anchor = AnchorStyles.Bottom | AnchorStyles.Right;
            btnOk.Location = new Point(249, 424);
            btnOk.Name = "btnOk";
            btnOk.Size = new Size(75, 23);
            btnOk.TabIndex = 19;
            btnOk.Text = "Ok";
            // 
            // btnCancel
            // 
            btnCancel.Anchor = AnchorStyles.Bottom | AnchorStyles.Right;
            btnCancel.Location = new Point(343, 424);
            btnCancel.Name = "btnCancel";
            btnCancel.Size = new Size(75, 23);
            btnCancel.TabIndex = 20;
            btnCancel.Text = "Отмена";
            // 
            // SalePurchaseRateForm
            // 
            AutoScaleDimensions = new SizeF(7F, 15F);
            AutoScaleMode = AutoScaleMode.Font;
            ClientSize = new Size(430, 459);
            Controls.Add(btnCancel);
            Controls.Add(btnOk);
            Controls.Add(txtComment);
            Controls.Add(lblComment);
            Controls.Add(numMaxProfit);
            Controls.Add(lblMaxProfit);
            Controls.Add(numOnCost);
            Controls.Add(lblOnCost);
            Controls.Add(numVat);
            Controls.Add(lblVat);
            Controls.Add(numCashBank);
            Controls.Add(lblCashBank);
            Controls.Add(numBankNonres);
            Controls.Add(lblBankNonres);
            Controls.Add(numBankRes);
            Controls.Add(lblBankRes);
            Controls.Add(numSalaryRate);
            Controls.Add(lblSalaryRate);
            Controls.Add(gridLines);
            Controls.Add(dtDate);
            Controls.Add(lblDate);
            MinimumSize = new Size(446, 498);
            Name = "SalePurchaseRateForm";
            StartPosition = FormStartPosition.CenterParent;
            Text = "Курсы";
            ((System.ComponentModel.ISupportInitialize)dtDate).EndInit();
            ((System.ComponentModel.ISupportInitialize)gridLines).EndInit();
            ((System.ComponentModel.ISupportInitialize)numSalaryRate).EndInit();
            ((System.ComponentModel.ISupportInitialize)numBankRes).EndInit();
            ((System.ComponentModel.ISupportInitialize)numBankNonres).EndInit();
            ((System.ComponentModel.ISupportInitialize)numCashBank).EndInit();
            ((System.ComponentModel.ISupportInitialize)numVat).EndInit();
            ((System.ComponentModel.ISupportInitialize)numOnCost).EndInit();
            ((System.ComponentModel.ISupportInitialize)numMaxProfit).EndInit();
            ((System.ComponentModel.ISupportInitialize)txtComment).EndInit();
            ((System.ComponentModel.ISupportInitialize)btnOk).EndInit();
            ((System.ComponentModel.ISupportInitialize)btnCancel).EndInit();
            ResumeLayout(false);
            PerformLayout();
        }

        #endregion

        private Label lblDate;
        private C1.Win.Calendar.C1DateEdit dtDate;
        private SmartLib.SmartGrid gridLines;
        private Label lblSalaryRate;
        private C1.Win.Input.C1NumericEdit numSalaryRate;
        private Label lblBankRes;
        private C1.Win.Input.C1NumericEdit numBankRes;
        private Label lblBankNonres;
        private C1.Win.Input.C1NumericEdit numBankNonres;
        private Label lblCashBank;
        private C1.Win.Input.C1NumericEdit numCashBank;
        private Label lblVat;
        private C1.Win.Input.C1NumericEdit numVat;
        private Label lblOnCost;
        private C1.Win.Input.C1NumericEdit numOnCost;
        private Label lblMaxProfit;
        private C1.Win.Input.C1NumericEdit numMaxProfit;
        private Label lblComment;
        private C1.Win.Input.C1TextBox txtComment;
        private C1.Win.Input.C1Button btnOk;
        private C1.Win.Input.C1Button btnCancel;
    }
}
