namespace GrpcWinForms.Objects.WhDocuments.WhDocumentView.Forms
{
    partial class InventoryActForm_New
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
            tsRequest = new ToolStrip();
            tsRefresh = new ToolStripButton();
            btnRevertStatus = new ToolStripButton();
            btnStatusesToolStrip = new ToolStripButton();
            c1SplitContainer1 = new C1.Win.SplitContainer.C1SplitContainer();
            spHead = new C1.Win.SplitContainer.C1SplitterPanel();
            btnApply = new C1.Win.Input.C1Button();
            btnCancel = new C1.Win.Input.C1Button();
            btnOk = new C1.Win.Input.C1Button();
            gbComment = new GroupBox();
            tbComment = new TextBox();
            gbBasic = new GroupBox();
            c1TextBox1 = new C1.Win.Input.C1TextBox();
            lContract = new C1.Win.Input.C1Label();
            lStockSender = new C1.Win.Input.C1Label();
            tbStockSender = new GrpcWinForms.Controls.TreeBox.TreeBox(components);
            gbOrderData = new GroupBox();
            c1DateEdit2 = new C1.Win.Calendar.C1DateEdit();
            lOrderNo = new C1.Win.Input.C1Label();
            lEndDate = new C1.Win.Input.C1Label();
            tbNo = new C1.Win.Input.C1TextBox();
            c1DateEdit1 = new C1.Win.Calendar.C1DateEdit();
            lOrderDate = new C1.Win.Input.C1Label();
            lBeginDate = new C1.Win.Input.C1Label();
            tbDate = new C1.Win.Calendar.C1DateEdit();
            lDateOperation = new C1.Win.Input.C1Label();
            tbDateOperation = new C1.Win.Calendar.C1DateEdit();
            spDetails = new C1.Win.SplitContainer.C1SplitterPanel();
            inventoryProductsGrid1 = new GrpcWinForms.Objects.WhDocuments.WhDocumentView.Controls.InventoryProductsGrid();
            tsRequest.SuspendLayout();
            ((System.ComponentModel.ISupportInitialize)c1SplitContainer1).BeginInit();
            c1SplitContainer1.SuspendLayout();
            spHead.SuspendLayout();
            ((System.ComponentModel.ISupportInitialize)btnApply).BeginInit();
            ((System.ComponentModel.ISupportInitialize)btnCancel).BeginInit();
            ((System.ComponentModel.ISupportInitialize)btnOk).BeginInit();
            gbComment.SuspendLayout();
            gbBasic.SuspendLayout();
            ((System.ComponentModel.ISupportInitialize)c1TextBox1).BeginInit();
            ((System.ComponentModel.ISupportInitialize)lContract).BeginInit();
            ((System.ComponentModel.ISupportInitialize)lStockSender).BeginInit();
            ((System.ComponentModel.ISupportInitialize)tbStockSender).BeginInit();
            gbOrderData.SuspendLayout();
            ((System.ComponentModel.ISupportInitialize)c1DateEdit2).BeginInit();
            ((System.ComponentModel.ISupportInitialize)lOrderNo).BeginInit();
            ((System.ComponentModel.ISupportInitialize)lEndDate).BeginInit();
            ((System.ComponentModel.ISupportInitialize)tbNo).BeginInit();
            ((System.ComponentModel.ISupportInitialize)c1DateEdit1).BeginInit();
            ((System.ComponentModel.ISupportInitialize)lOrderDate).BeginInit();
            ((System.ComponentModel.ISupportInitialize)lBeginDate).BeginInit();
            ((System.ComponentModel.ISupportInitialize)tbDate).BeginInit();
            ((System.ComponentModel.ISupportInitialize)lDateOperation).BeginInit();
            ((System.ComponentModel.ISupportInitialize)tbDateOperation).BeginInit();
            spDetails.SuspendLayout();
            SuspendLayout();
            // 
            // tsRequest
            // 
            tsRequest.ImageScalingSize = new Size(24, 24);
            tsRequest.Items.AddRange(new ToolStripItem[] { tsRefresh, btnRevertStatus, btnStatusesToolStrip });
            tsRequest.Location = new Point(0, 0);
            tsRequest.Name = "tsRequest";
            tsRequest.Size = new Size(1030, 31);
            tsRequest.TabIndex = 3;
            tsRequest.Text = "toolStrip1";
            // 
            // tsRefresh
            // 
            tsRefresh.Alignment = ToolStripItemAlignment.Right;
            tsRefresh.Image = Properties.Resources.icons8_refresh_50;
            tsRefresh.ImageTransparentColor = Color.Magenta;
            tsRefresh.Name = "tsRefresh";
            tsRefresh.Size = new Size(89, 28);
            tsRefresh.Text = "Обновить";
            // 
            // btnRevertStatus
            // 
            btnRevertStatus.Alignment = ToolStripItemAlignment.Right;
            btnRevertStatus.DisplayStyle = ToolStripItemDisplayStyle.Text;
            btnRevertStatus.Name = "btnRevertStatus";
            btnRevertStatus.Size = new Size(97, 28);
            btnRevertStatus.Text = "Откатить статус";
            btnRevertStatus.ToolTipText = "Откатить последний переход статуса";
            // 
            // btnStatusesToolStrip
            // 
            btnStatusesToolStrip.Image = Properties.Resources.icons8_checklist_50_2;
            btnStatusesToolStrip.Name = "btnStatusesToolStrip";
            btnStatusesToolStrip.Size = new Size(80, 28);
            btnStatusesToolStrip.Text = "Статусы";
            btnStatusesToolStrip.ToolTipText = "Статусы документа";
            // 
            // c1SplitContainer1
            // 
            c1SplitContainer1.AutoSizeElement = C1.Framework.AutoSizeElement.Both;
            c1SplitContainer1.Dock = DockStyle.Fill;
            c1SplitContainer1.HeaderButtonBackColor = Color.Transparent;
            c1SplitContainer1.Location = new Point(0, 31);
            c1SplitContainer1.Name = "c1SplitContainer1";
            c1SplitContainer1.Panels.Add(spHead);
            c1SplitContainer1.Panels.Add(spDetails);
            c1SplitContainer1.Size = new Size(1030, 489);
            c1SplitContainer1.TabIndex = 4;
            // 
            // spHead
            // 
            spHead.Collapsible = true;
            spHead.Controls.Add(btnApply);
            spHead.Controls.Add(btnCancel);
            spHead.Controls.Add(btnOk);
            spHead.Controls.Add(gbComment);
            spHead.Controls.Add(gbBasic);
            spHead.Controls.Add(gbOrderData);
            spHead.Height = 185;
            spHead.KeepRelativeSize = false;
            spHead.Location = new Point(0, 21);
            spHead.MinHeight = 185;
            spHead.Name = "spHead";
            spHead.Size = new Size(1030, 157);
            spHead.SizeRatio = 38.144D;
            spHead.TabIndex = 0;
            spHead.Text = "Заголовок";
            // 
            // btnApply
            // 
            btnApply.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            btnApply.Location = new Point(939, 115);
            btnApply.Name = "btnApply";
            btnApply.Size = new Size(75, 23);
            btnApply.TabIndex = 6;
            btnApply.Text = "Применить";
            // 
            // btnCancel
            // 
            btnCancel.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            btnCancel.Location = new Point(858, 115);
            btnCancel.Name = "btnCancel";
            btnCancel.Size = new Size(75, 23);
            btnCancel.TabIndex = 5;
            btnCancel.Text = "Cancel";
            // 
            // btnOk
            // 
            btnOk.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            btnOk.Location = new Point(777, 115);
            btnOk.Name = "btnOk";
            btnOk.Size = new Size(75, 23);
            btnOk.TabIndex = 4;
            btnOk.Text = "Ok";
            // 
            // gbComment
            // 
            gbComment.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            gbComment.Controls.Add(tbComment);
            gbComment.Location = new Point(694, 12);
            gbComment.Name = "gbComment";
            gbComment.Padding = new Padding(6, 3, 6, 6);
            gbComment.Size = new Size(326, 80);
            gbComment.TabIndex = 3;
            gbComment.TabStop = false;
            gbComment.Text = "Комментарий";
            // 
            // tbComment
            // 
            tbComment.Dock = DockStyle.Fill;
            tbComment.Location = new Point(6, 19);
            tbComment.Multiline = true;
            tbComment.Name = "tbComment";
            tbComment.ScrollBars = ScrollBars.Vertical;
            tbComment.Size = new Size(314, 55);
            tbComment.TabIndex = 0;
            // 
            // gbBasic
            // 
            gbBasic.Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right;
            gbBasic.Controls.Add(c1TextBox1);
            gbBasic.Controls.Add(lContract);
            gbBasic.Controls.Add(lStockSender);
            gbBasic.Controls.Add(tbStockSender);
            gbBasic.Location = new Point(11, 98);
            gbBasic.MinimumSize = new Size(677, 52);
            gbBasic.Name = "gbBasic";
            gbBasic.Size = new Size(677, 52);
            gbBasic.TabIndex = 2;
            gbBasic.TabStop = false;
            gbBasic.Text = "Основание";
            // 
            // c1TextBox1
            // 
            c1TextBox1.Location = new Point(125, 18);
            c1TextBox1.Name = "c1TextBox1";
            c1TextBox1.Size = new Size(217, 23);
            c1TextBox1.TabIndex = 1;
            c1TextBox1.Value = "";
            // 
            // lContract
            // 
            lContract.Location = new Point(6, 19);
            lContract.Name = "lContract";
            lContract.Size = new Size(113, 21);
            lContract.TabIndex = 0;
            lContract.Text = "Приказ:";
            lContract.TextAlign = ContentAlignment.MiddleRight;
            // 
            // lStockSender
            // 
            lStockSender.Location = new Point(381, 19);
            lStockSender.Name = "lStockSender";
            lStockSender.Size = new Size(80, 21);
            lStockSender.TabIndex = 2;
            lStockSender.Text = "Склад:";
            lStockSender.TextAlign = ContentAlignment.MiddleRight;
            // 
            // tbStockSender
            // 
            tbStockSender.Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right;
            tbStockSender.Location = new Point(467, 18);
            tbStockSender.Name = "tbStockSender";
            tbStockSender.Placeholder = "Склад / место отправителя ";
            tbStockSender.Size = new Size(204, 23);
            tbStockSender.TabIndex = 3;
            tbStockSender.Value = "";
            // 
            // gbOrderData
            // 
            gbOrderData.Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right;
            gbOrderData.Controls.Add(c1DateEdit2);
            gbOrderData.Controls.Add(lOrderNo);
            gbOrderData.Controls.Add(lEndDate);
            gbOrderData.Controls.Add(tbNo);
            gbOrderData.Controls.Add(c1DateEdit1);
            gbOrderData.Controls.Add(lOrderDate);
            gbOrderData.Controls.Add(lBeginDate);
            gbOrderData.Controls.Add(tbDate);
            gbOrderData.Controls.Add(lDateOperation);
            gbOrderData.Controls.Add(tbDateOperation);
            gbOrderData.Font = new Font("Segoe UI", 9F);
            gbOrderData.Location = new Point(11, 12);
            gbOrderData.MinimumSize = new Size(677, 52);
            gbOrderData.Name = "gbOrderData";
            gbOrderData.Size = new Size(677, 80);
            gbOrderData.TabIndex = 1;
            gbOrderData.TabStop = false;
            gbOrderData.Text = "Документ";
            // 
            // c1DateEdit2
            // 
            c1DateEdit2.ButtonsSettings.UpDownButton.Visible = false;
            c1DateEdit2.Location = new Point(347, 46);
            c1DateEdit2.Name = "c1DateEdit2";
            c1DateEdit2.Size = new Size(100, 23);
            c1DateEdit2.TabIndex = 7;
            // 
            // lOrderNo
            // 
            lOrderNo.Location = new Point(3, 18);
            lOrderNo.Name = "lOrderNo";
            lOrderNo.Size = new Size(115, 21);
            lOrderNo.TabIndex = 0;
            lOrderNo.Text = "Номер документа:";
            lOrderNo.TextAlign = ContentAlignment.MiddleRight;
            // 
            // lEndDate
            // 
            lEndDate.AutoSize = true;
            lEndDate.Location = new Point(230, 47);
            lEndDate.Name = "lEndDate";
            lEndDate.Size = new Size(111, 21);
            lEndDate.TabIndex = 6;
            lEndDate.Text = "Дата завершения:";
            // 
            // tbNo
            // 
            tbNo.Location = new Point(124, 16);
            tbNo.Name = "tbNo";
            tbNo.Size = new Size(100, 23);
            tbNo.TabIndex = 1;
            tbNo.Value = "";
            // 
            // c1DateEdit1
            // 
            c1DateEdit1.ButtonsSettings.UpDownButton.Visible = false;
            c1DateEdit1.Location = new Point(124, 46);
            c1DateEdit1.Name = "c1DateEdit1";
            c1DateEdit1.Size = new Size(100, 23);
            c1DateEdit1.TabIndex = 5;
            // 
            // lOrderDate
            // 
            lOrderDate.AutoSize = true;
            lOrderDate.Location = new Point(239, 17);
            lOrderDate.Name = "lOrderDate";
            lOrderDate.Size = new Size(102, 21);
            lOrderDate.TabIndex = 2;
            lOrderDate.Text = "Дата документа:";
            // 
            // lBeginDate
            // 
            lBeginDate.AutoSize = true;
            lBeginDate.Location = new Point(35, 45);
            lBeginDate.Name = "lBeginDate";
            lBeginDate.Size = new Size(83, 21);
            lBeginDate.TabIndex = 4;
            lBeginDate.Text = "Дата начала:";
            // 
            // tbDate
            // 
            tbDate.ButtonsSettings.UpDownButton.Visible = false;
            tbDate.Calendar.MaxDate = new DateTime(2099, 12, 31, 23, 59, 0, 0);
            tbDate.Calendar.MinDate = new DateTime(2000, 1, 1, 0, 0, 0, 0);
            tbDate.DisplayFormat.FormatType = C1.Win.Input.FormatType.ShortDate;
            tbDate.DisplayFormat.Inherit = C1.Win.Input.FormatInfoInheritProperties.CustomFormat | C1.Win.Input.FormatInfoInheritProperties.NullText | C1.Win.Input.FormatInfoInheritProperties.EmptyAsNull | C1.Win.Input.FormatInfoInheritProperties.TrimStart | C1.Win.Input.FormatInfoInheritProperties.TrimEnd | C1.Win.Input.FormatInfoInheritProperties.CalendarType;
            tbDate.EditFormat.FormatType = C1.Win.Input.FormatType.ShortDate;
            tbDate.EditFormat.Inherit = C1.Win.Input.FormatInfoInheritProperties.CustomFormat | C1.Win.Input.FormatInfoInheritProperties.NullText | C1.Win.Input.FormatInfoInheritProperties.EmptyAsNull | C1.Win.Input.FormatInfoInheritProperties.TrimStart | C1.Win.Input.FormatInfoInheritProperties.TrimEnd | C1.Win.Input.FormatInfoInheritProperties.CalendarType;
            tbDate.FormatType = C1.Win.Input.FormatType.ShortDate;
            tbDate.Location = new Point(347, 16);
            tbDate.Name = "tbDate";
            tbDate.Size = new Size(100, 23);
            tbDate.TabIndex = 3;
            // 
            // lDateOperation
            // 
            lDateOperation.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            lDateOperation.AutoSize = true;
            lDateOperation.Location = new Point(467, 45);
            lDateOperation.Name = "lDateOperation";
            lDateOperation.Size = new Size(98, 21);
            lDateOperation.TabIndex = 8;
            lDateOperation.Text = "Дата операции:";
            // 
            // tbDateOperation
            // 
            tbDateOperation.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            tbDateOperation.ButtonsSettings.UpDownButton.Visible = false;
            tbDateOperation.Calendar.MaxDate = new DateTime(2099, 12, 31, 23, 59, 0, 0);
            tbDateOperation.Calendar.MinDate = new DateTime(2000, 1, 1, 0, 0, 0, 0);
            tbDateOperation.FormatType = C1.Win.Input.FormatType.ShortTime;
            tbDateOperation.Location = new Point(571, 45);
            tbDateOperation.Name = "tbDateOperation";
            tbDateOperation.Size = new Size(100, 23);
            tbDateOperation.TabIndex = 9;
            // 
            // spDetails
            // 
            spDetails.Controls.Add(inventoryProductsGrid1);
            spDetails.Height = 300;
            spDetails.Location = new Point(0, 210);
            spDetails.Name = "spDetails";
            spDetails.Size = new Size(1030, 279);
            spDetails.TabIndex = 1;
            spDetails.Text = "Товары, работы, услуги";
            // 
            // inventoryProductsGrid1
            // 
            inventoryProductsGrid1.Dock = DockStyle.Fill;
            inventoryProductsGrid1.Location = new Point(0, 0);
            inventoryProductsGrid1.Name = "inventoryProductsGrid1";
            inventoryProductsGrid1.Size = new Size(1030, 279);
            inventoryProductsGrid1.TabIndex = 0;
            // 
            // InventoryActForm_New
            // 
            AutoScaleDimensions = new SizeF(7F, 15F);
            AutoScaleMode = AutoScaleMode.Font;
            ClientSize = new Size(1030, 520);
            Controls.Add(c1SplitContainer1);
            Controls.Add(tsRequest);
            MinimumSize = new Size(1046, 559);
            Name = "InventoryActForm_New";
            Text = "Акт инвенторизации";
            tsRequest.ResumeLayout(false);
            tsRequest.PerformLayout();
            ((System.ComponentModel.ISupportInitialize)c1SplitContainer1).EndInit();
            c1SplitContainer1.ResumeLayout(false);
            spHead.ResumeLayout(false);
            ((System.ComponentModel.ISupportInitialize)btnApply).EndInit();
            ((System.ComponentModel.ISupportInitialize)btnCancel).EndInit();
            ((System.ComponentModel.ISupportInitialize)btnOk).EndInit();
            gbComment.ResumeLayout(false);
            gbComment.PerformLayout();
            gbBasic.ResumeLayout(false);
            gbBasic.PerformLayout();
            ((System.ComponentModel.ISupportInitialize)c1TextBox1).EndInit();
            ((System.ComponentModel.ISupportInitialize)lContract).EndInit();
            ((System.ComponentModel.ISupportInitialize)lStockSender).EndInit();
            ((System.ComponentModel.ISupportInitialize)tbStockSender).EndInit();
            gbOrderData.ResumeLayout(false);
            gbOrderData.PerformLayout();
            ((System.ComponentModel.ISupportInitialize)c1DateEdit2).EndInit();
            ((System.ComponentModel.ISupportInitialize)lOrderNo).EndInit();
            ((System.ComponentModel.ISupportInitialize)lEndDate).EndInit();
            ((System.ComponentModel.ISupportInitialize)tbNo).EndInit();
            ((System.ComponentModel.ISupportInitialize)c1DateEdit1).EndInit();
            ((System.ComponentModel.ISupportInitialize)lOrderDate).EndInit();
            ((System.ComponentModel.ISupportInitialize)lBeginDate).EndInit();
            ((System.ComponentModel.ISupportInitialize)tbDate).EndInit();
            ((System.ComponentModel.ISupportInitialize)lDateOperation).EndInit();
            ((System.ComponentModel.ISupportInitialize)tbDateOperation).EndInit();
            spDetails.ResumeLayout(false);
            ResumeLayout(false);
            PerformLayout();
        }

        #endregion

        private ToolStrip tsRequest;
        private ToolStripButton tsRefresh;
        private ToolStripButton btnRevertStatus;
        private ToolStripButton btnStatusesToolStrip;
        private C1.Win.SplitContainer.C1SplitContainer c1SplitContainer1;
        private C1.Win.SplitContainer.C1SplitterPanel spHead;
        private GroupBox gbComment;
        private TextBox tbComment;
        private GroupBox gbBasic;
        private C1.Win.Input.C1Label lContract;
        private C1.Win.Input.C1Label lStockSender;
        private GrpcWinForms.Controls.TreeBox.TreeBox tbStockSender;
        private GroupBox gbOrderData;
        private C1.Win.Input.C1Label lOrderNo;
        private C1.Win.Input.C1TextBox tbNo;
        private C1.Win.Input.C1Label lOrderDate;
        private C1.Win.Calendar.C1DateEdit tbDate;
        private C1.Win.Input.C1Label lDateOperation;
        private C1.Win.Calendar.C1DateEdit tbDateOperation;
        private C1.Win.SplitContainer.C1SplitterPanel spDetails;
        private C1.Win.Input.C1TextBox c1TextBox1;
        private C1.Win.Calendar.C1DateEdit c1DateEdit2;
        private C1.Win.Input.C1Label lEndDate;
        private C1.Win.Calendar.C1DateEdit c1DateEdit1;
        private C1.Win.Input.C1Label lBeginDate;
        private C1.Win.Input.C1Button btnCancel;
        private C1.Win.Input.C1Button btnOk;
        private Controls.InventoryProductsGrid inventoryProductsGrid1;
        private C1.Win.Input.C1Button btnApply;
    }
}