namespace GrpcWinForms.Objects.WhDocuments.WhDocumentView.Forms
{
    partial class OrderReserveForm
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
            System.ComponentModel.ComponentResourceManager resources = new System.ComponentModel.ComponentResourceManager(typeof(OrderReserveForm));
            GrpcCommonNet.Library.Common.Contragent contragent3 = new GrpcCommonNet.Library.Common.Contragent();
            GrpcCommonNet.Library.Common.Contragent contragent1 = new GrpcCommonNet.Library.Common.Contragent();
            c1SplitContainer1 = new C1.Win.SplitContainer.C1SplitContainer();
            spHead = new C1.Win.SplitContainer.C1SplitterPanel();
            btnOk = new Button();
            btnCancel = new Button();
            btnApply = new Button();
            gbComment = new GroupBox();
            tbComment = new TextBox();
            sumContractControl1 = new GrpcWinForms.Objects.Contracts.Forms.Controls.SumContractControl();
            gbBasic = new GroupBox();
            sbContract = new SmartLib.Base.SmartBox.SmartBox(components);
            lBasic = new C1.Win.Input.C1Label();
            sbBasic = new SmartLib.Base.SmartBox.SmartBox(components);
            lContract = new C1.Win.Input.C1Label();
            gbSenderRecipient = new GroupBox();
            lSender = new C1.Win.Input.C1Label();
            cddSender = new GrpcWinForms.Objects.Contragents.Components.CompanyDropDown(components);
            lRecipient = new C1.Win.Input.C1Label();
            cddRecipient = new GrpcWinForms.Objects.Contragents.Components.CompanyDropDown(components);
            lStockSender = new C1.Win.Input.C1Label();
            tbStockRecipient = new GrpcWinForms.Controls.TreeBox.TreeBox(components);
            lStockRecipient = new C1.Win.Input.C1Label();
            tbStockSender = new GrpcWinForms.Controls.TreeBox.TreeBox(components);
            gbOrderData = new GroupBox();
            lOrderNo = new C1.Win.Input.C1Label();
            tbNo = new C1.Win.Input.C1TextBox();
            lOrderDate = new C1.Win.Input.C1Label();
            tbDate = new C1.Win.Calendar.C1DateEdit();
            lReserveDays = new Label();
            lReserveDateFrom = new C1.Win.Input.C1Label();
            dtReserveDateFrom = new C1.Win.Calendar.C1DateEdit();
            spDetails = new C1.Win.SplitContainer.C1SplitterPanel();
            productsGrid1 = new GrpcWinForms.Objects.WhDocuments.WhDocumentView.Controls.ProductsGrid();
            c1DockingTab1 = new C1.Win.Command.C1DockingTab();
            c1DockingTabPage1 = new C1.Win.Command.C1DockingTabPage();
            tsRequest = new ToolStrip();
            tsRefresh = new ToolStripButton();
            btnStatusesToolStrip = new ToolStripButton();
            btnRevertStatus = new ToolStripButton();
            lReserveDateTo = new C1.Win.Input.C1Label();
            dtReserveDateTo = new C1.Win.Calendar.C1DateEdit();
            ((System.ComponentModel.ISupportInitialize)c1SplitContainer1).BeginInit();
            c1SplitContainer1.SuspendLayout();
            spHead.SuspendLayout();
            gbComment.SuspendLayout();
            gbBasic.SuspendLayout();
            ((System.ComponentModel.ISupportInitialize)sbContract).BeginInit();
            ((System.ComponentModel.ISupportInitialize)lBasic).BeginInit();
            ((System.ComponentModel.ISupportInitialize)sbBasic).BeginInit();
            ((System.ComponentModel.ISupportInitialize)lContract).BeginInit();
            gbSenderRecipient.SuspendLayout();
            ((System.ComponentModel.ISupportInitialize)lSender).BeginInit();
            ((System.ComponentModel.ISupportInitialize)cddSender).BeginInit();
            ((System.ComponentModel.ISupportInitialize)lRecipient).BeginInit();
            ((System.ComponentModel.ISupportInitialize)cddRecipient).BeginInit();
            ((System.ComponentModel.ISupportInitialize)lStockSender).BeginInit();
            ((System.ComponentModel.ISupportInitialize)tbStockRecipient).BeginInit();
            ((System.ComponentModel.ISupportInitialize)lStockRecipient).BeginInit();
            ((System.ComponentModel.ISupportInitialize)tbStockSender).BeginInit();
            gbOrderData.SuspendLayout();
            ((System.ComponentModel.ISupportInitialize)lOrderNo).BeginInit();
            ((System.ComponentModel.ISupportInitialize)tbNo).BeginInit();
            ((System.ComponentModel.ISupportInitialize)lOrderDate).BeginInit();
            ((System.ComponentModel.ISupportInitialize)tbDate).BeginInit();
            ((System.ComponentModel.ISupportInitialize)lReserveDateFrom).BeginInit();
            ((System.ComponentModel.ISupportInitialize)dtReserveDateFrom).BeginInit();
            spDetails.SuspendLayout();
            ((System.ComponentModel.ISupportInitialize)c1DockingTab1).BeginInit();
            c1DockingTab1.SuspendLayout();
            c1DockingTabPage1.SuspendLayout();
            tsRequest.SuspendLayout();
            ((System.ComponentModel.ISupportInitialize)lReserveDateTo).BeginInit();
            ((System.ComponentModel.ISupportInitialize)dtReserveDateTo).BeginInit();
            SuspendLayout();
            // 
            // c1SplitContainer1
            // 
            c1SplitContainer1.AutoSizeElement = C1.Framework.AutoSizeElement.Both;
            c1SplitContainer1.Dock = DockStyle.Fill;
            c1SplitContainer1.HeaderButtonBackColor = Color.Transparent;
            c1SplitContainer1.Location = new Point(0, 0);
            c1SplitContainer1.Name = "c1SplitContainer1";
            c1SplitContainer1.Panels.Add(spHead);
            c1SplitContainer1.Panels.Add(spDetails);
            c1SplitContainer1.Size = new Size(1062, 514);
            c1SplitContainer1.TabIndex = 2;
            // 
            // spHead
            // 
            spHead.Collapsible = true;
            spHead.Controls.Add(btnOk);
            spHead.Controls.Add(btnCancel);
            spHead.Controls.Add(btnApply);
            spHead.Controls.Add(sumContractControl1);
            spHead.Controls.Add(gbComment);
            spHead.Controls.Add(gbBasic);
            spHead.Controls.Add(gbSenderRecipient);
            spHead.Controls.Add(gbOrderData);
            spHead.Height = 290;
            spHead.KeepRelativeSize = false;
            spHead.Location = new Point(0, 21);
            spHead.MinHeight = 290;
            spHead.Name = "spHead";
            spHead.Size = new Size(1062, 262);
            spHead.SizeRatio = 56.863D;
            spHead.TabIndex = 0;
            spHead.Text = "Заголовок";
            // 
            // btnOk
            // 
            btnOk.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            btnOk.Location = new Point(802, 236);
            btnOk.Name = "btnOk";
            btnOk.Size = new Size(80, 23);
            btnOk.TabIndex = 24;
            btnOk.Text = "Ok";
            btnOk.UseVisualStyleBackColor = true;
            // 
            // btnCancel
            // 
            btnCancel.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            btnCancel.Location = new Point(888, 236);
            btnCancel.Name = "btnCancel";
            btnCancel.Size = new Size(80, 23);
            btnCancel.TabIndex = 23;
            btnCancel.Text = "Cancel";
            btnCancel.UseVisualStyleBackColor = true;
            // 
            // btnApply
            // 
            btnApply.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            btnApply.Location = new Point(974, 236);
            btnApply.Name = "btnApply";
            btnApply.Size = new Size(80, 23);
            btnApply.TabIndex = 26;
            btnApply.Text = "Применить";
            btnApply.UseVisualStyleBackColor = true;
            // 
            // sumContractControl1
            // 
            sumContractControl1.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            sumContractControl1.Location = new Point(777, 12);
            sumContractControl1.MinimumSize = new Size(277, 136);
            sumContractControl1.Name = "sumContractControl1";
            sumContractControl1.ReadOnly = false;
            sumContractControl1.Size = new Size(277, 136);
            sumContractControl1.TabIndex = 22;
            // 
            // gbComment
            // 
            gbComment.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            gbComment.Controls.Add(tbComment);
            gbComment.Location = new Point(777, 150);
            gbComment.Name = "gbComment";
            gbComment.Padding = new Padding(6, 3, 6, 6);
            gbComment.Size = new Size(277, 80);
            gbComment.TabIndex = 22;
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
            tbComment.Size = new Size(265, 55);
            tbComment.TabIndex = 23;
            // 
            // gbBasic
            // 
            gbBasic.Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right;
            gbBasic.Controls.Add(sbContract);
            gbBasic.Controls.Add(lBasic);
            gbBasic.Controls.Add(sbBasic);
            gbBasic.Controls.Add(lContract);
            gbBasic.Location = new Point(11, 150);
            gbBasic.MinimumSize = new Size(726, 52);
            gbBasic.Name = "gbBasic";
            gbBasic.Size = new Size(760, 109);
            gbBasic.TabIndex = 21;
            gbBasic.TabStop = false;
            gbBasic.Text = "Основание";
            // 
            // sbContract
            // 
            sbContract.Location = new Point(125, 19);
            sbContract.Name = "sbContract";
            sbContract.Placeholder = "Контракт от даты";
            sbContract.ReadOnly = true;
            sbContract.Size = new Size(309, 23);
            sbContract.TabIndex = 17;
            sbContract.Value = "";
            // 
            // lBasic
            // 
            lBasic.Location = new Point(433, 20);
            lBasic.Name = "lBasic";
            lBasic.Size = new Size(81, 21);
            lBasic.TabIndex = 18;
            lBasic.Text = "Заявка:";
            lBasic.TextAlign = ContentAlignment.MiddleRight;
            // 
            // sbBasic
            // 
            sbBasic.Location = new Point(520, 19);
            sbBasic.Name = "sbBasic";
            sbBasic.Placeholder = "Заявка от даты";
            sbBasic.Size = new Size(232, 23);
            sbBasic.TabIndex = 19;
            sbBasic.Value = "";
            // 
            // lContract
            // 
            lContract.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            lContract.Location = new Point(20, 20);
            lContract.Name = "lContract";
            lContract.Size = new Size(99, 21);
            lContract.TabIndex = 16;
            lContract.Text = "Контракт:";
            lContract.TextAlign = ContentAlignment.MiddleRight;
            // 
            // gbSenderRecipient
            // 
            gbSenderRecipient.Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right;
            gbSenderRecipient.Controls.Add(lSender);
            gbSenderRecipient.Controls.Add(cddSender);
            gbSenderRecipient.Controls.Add(lRecipient);
            gbSenderRecipient.Controls.Add(cddRecipient);
            gbSenderRecipient.Controls.Add(lStockSender);
            gbSenderRecipient.Controls.Add(tbStockRecipient);
            gbSenderRecipient.Controls.Add(lStockRecipient);
            gbSenderRecipient.Controls.Add(tbStockSender);
            gbSenderRecipient.Location = new Point(11, 67);
            gbSenderRecipient.MinimumSize = new Size(726, 79);
            gbSenderRecipient.Name = "gbSenderRecipient";
            gbSenderRecipient.Size = new Size(760, 79);
            gbSenderRecipient.TabIndex = 20;
            gbSenderRecipient.TabStop = false;
            gbSenderRecipient.Text = "Отправитель / Получатель";
            // 
            // lSender
            // 
            lSender.Location = new Point(4, 17);
            lSender.Name = "lSender";
            lSender.Size = new Size(115, 21);
            lSender.TabIndex = 8;
            lSender.Text = "Отправитель:";
            lSender.TextAlign = ContentAlignment.MiddleRight;
            // 
            // cddSender
            // 
            cddSender.Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right;
            cddSender.ButtonsSettings.CustomButton.Icon = new C1.Framework.C1BitmapIcon(null, new Size(16, 16), Color.Transparent, (Image)resources.GetObject("cddSender.ButtonsSettings.CustomButton.Icon"));
            cddSender.ButtonsSettings.CustomButton.Visible = true;
            cddSender.DropDownAlign = C1.Framework.DropDownAlignment.Left;
            cddSender.DropDownWidth = 300;
            cddSender.GetDataSourceFunc = null;
            cddSender.Location = new Point(124, 16);
            cddSender.Name = "cddSender";
            cddSender.Placeholder = "Своя организация";
            contragent3.CountryId = 0;
            contragent3.CountrySymbol = "";
            contragent3.Entity = null;
            contragent3.Id = 0;
            contragent3.Name = "";
            contragent3.Person = null;
            contragent3.Prefix = "";
            contragent3.Taxno = "";
            contragent3.Type = GrpcCommonNet.Library.Common.ContragentType.Entity;
            cddSender.SelectedCompany = contragent3;
            cddSender.Size = new Size(309, 23);
            cddSender.TabIndex = 9;
            cddSender.Value = "";
            // 
            // lRecipient
            // 
            lRecipient.Location = new Point(4, 46);
            lRecipient.Name = "lRecipient";
            lRecipient.Size = new Size(115, 21);
            lRecipient.TabIndex = 12;
            lRecipient.Text = "Получатель:";
            lRecipient.TextAlign = ContentAlignment.MiddleRight;
            // 
            // cddRecipient
            // 
            cddRecipient.Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right;
            cddRecipient.ButtonsSettings.CustomButton.Icon = new C1.Framework.C1BitmapIcon(null, new Size(16, 16), Color.Transparent, (Image)resources.GetObject("cddRecipient.ButtonsSettings.CustomButton.Icon"));
            cddRecipient.ButtonsSettings.CustomButton.Visible = true;
            cddRecipient.DropDownAlign = C1.Framework.DropDownAlignment.Left;
            cddRecipient.DropDownWidth = 300;
            cddRecipient.GetDataSourceFunc = null;
            cddRecipient.Location = new Point(125, 45);
            cddRecipient.Name = "cddRecipient";
            cddRecipient.Placeholder = "Физ. или юр. лицо";
            contragent1.CountryId = 0;
            contragent1.CountrySymbol = "";
            contragent1.Entity = null;
            contragent1.Id = 0;
            contragent1.Name = "";
            contragent1.Person = null;
            contragent1.Prefix = "";
            contragent1.Taxno = "";
            contragent1.Type = GrpcCommonNet.Library.Common.ContragentType.Entity;
            cddRecipient.SelectedCompany = contragent1;
            cddRecipient.Size = new Size(308, 23);
            cddRecipient.TabIndex = 13;
            cddRecipient.Value = "";
            // 
            // lStockSender
            // 
            lStockSender.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            lStockSender.Location = new Point(444, 17);
            lStockSender.Name = "lStockSender";
            lStockSender.Size = new Size(70, 21);
            lStockSender.TabIndex = 10;
            lStockSender.Text = "Со склада:";
            lStockSender.TextAlign = ContentAlignment.MiddleRight;
            // 
            // tbStockRecipient
            // 
            tbStockRecipient.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            tbStockRecipient.Location = new Point(520, 45);
            tbStockRecipient.Name = "tbStockRecipient";
            tbStockRecipient.Placeholder = "Склад / место получателя";
            tbStockRecipient.Size = new Size(232, 23);
            tbStockRecipient.TabIndex = 15;
            tbStockRecipient.Value = "";
            // 
            // lStockRecipient
            // 
            lStockRecipient.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            lStockRecipient.Location = new Point(444, 46);
            lStockRecipient.Name = "lStockRecipient";
            lStockRecipient.Size = new Size(70, 21);
            lStockRecipient.TabIndex = 14;
            lStockRecipient.Text = "На склад:";
            lStockRecipient.TextAlign = ContentAlignment.MiddleRight;
            // 
            // tbStockSender
            // 
            tbStockSender.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            tbStockSender.Location = new Point(520, 16);
            tbStockSender.Name = "tbStockSender";
            tbStockSender.Placeholder = "Склад / место отправителя ";
            tbStockSender.Size = new Size(232, 23);
            tbStockSender.TabIndex = 11;
            tbStockSender.Value = "";
            // 
            // gbOrderData
            // 
            gbOrderData.Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right;
            gbOrderData.Controls.Add(lReserveDateTo);
            gbOrderData.Controls.Add(dtReserveDateTo);
            gbOrderData.Controls.Add(lOrderNo);
            gbOrderData.Controls.Add(tbNo);
            gbOrderData.Controls.Add(lOrderDate);
            gbOrderData.Controls.Add(tbDate);
            gbOrderData.Controls.Add(lReserveDays);
            gbOrderData.Controls.Add(lReserveDateFrom);
            gbOrderData.Controls.Add(dtReserveDateFrom);
            gbOrderData.Font = new Font("Segoe UI", 9F);
            gbOrderData.Location = new Point(11, 12);
            gbOrderData.MinimumSize = new Size(726, 52);
            gbOrderData.Name = "gbOrderData";
            gbOrderData.Size = new Size(760, 52);
            gbOrderData.TabIndex = 19;
            gbOrderData.TabStop = false;
            gbOrderData.Text = "Документ";
            // 
            // lOrderNo
            // 
            lOrderNo.Location = new Point(4, 18);
            lOrderNo.Name = "lOrderNo";
            lOrderNo.Size = new Size(115, 21);
            lOrderNo.TabIndex = 0;
            lOrderNo.Text = "Номер документа:";
            lOrderNo.TextAlign = ContentAlignment.MiddleRight;
            // 
            // tbNo
            // 
            tbNo.Location = new Point(124, 17);
            tbNo.Name = "tbNo";
            tbNo.Size = new Size(83, 23);
            tbNo.TabIndex = 1;
            tbNo.Value = "";
            // 
            // lOrderDate
            // 
            lOrderDate.AutoSize = true;
            lOrderDate.Location = new Point(213, 18);
            lOrderDate.Name = "lOrderDate";
            lOrderDate.Size = new Size(28, 21);
            lOrderDate.TabIndex = 2;
            lOrderDate.Text = "от:";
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
            tbDate.Location = new Point(247, 17);
            tbDate.Name = "tbDate";
            tbDate.Size = new Size(100, 23);
            tbDate.TabIndex = 3;
            // 
            // lReserveDays
            // 
            lReserveDays.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            lReserveDays.Location = new Point(353, 18);
            lReserveDays.Name = "lReserveDays";
            lReserveDays.Size = new Size(98, 21);
            lReserveDays.TabIndex = 8;
            lReserveDays.TextAlign = ContentAlignment.MiddleLeft;
            // 
            // lReserveDateFrom
            // 
            lReserveDateFrom.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            lReserveDateFrom.AutoSize = true;
            lReserveDateFrom.Location = new Point(455, 18);
            lReserveDateFrom.Name = "lReserveDateFrom";
            lReserveDateFrom.Size = new Size(59, 21);
            lReserveDateFrom.TabIndex = 4;
            lReserveDateFrom.Text = "Бронь с:";
            // 
            // dtReserveDateFrom
            // 
            dtReserveDateFrom.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            dtReserveDateFrom.ButtonsSettings.UpDownButton.Visible = false;
            dtReserveDateFrom.Calendar.MaxDate = new DateTime(2099, 12, 31, 23, 59, 0, 0);
            dtReserveDateFrom.Calendar.MinDate = new DateTime(2000, 1, 1, 0, 0, 0, 0);
            dtReserveDateFrom.FormatType = C1.Win.Input.FormatType.ShortDate;
            dtReserveDateFrom.Location = new Point(520, 16);
            dtReserveDateFrom.Name = "dtReserveDateFrom";
            dtReserveDateFrom.Size = new Size(100, 23);
            dtReserveDateFrom.TabIndex = 5;
            // 
            // spDetails
            // 
            spDetails.Controls.Add(productsGrid1);
            spDetails.Height = 220;
            spDetails.Location = new Point(0, 315);
            spDetails.Name = "spDetails";
            spDetails.Size = new Size(1062, 199);
            spDetails.TabIndex = 1;
            spDetails.Text = "Товары, работы, услуги";
            // 
            // productsGrid1
            // 
            productsGrid1.Dock = DockStyle.Fill;
            productsGrid1.Location = new Point(0, 0);
            productsGrid1.Name = "productsGrid1";
            productsGrid1.Size = new Size(1062, 199);
            productsGrid1.TabIndex = 0;
            // 
            // c1DockingTab1
            // 
            c1DockingTab1.Controls.Add(c1DockingTabPage1);
            c1DockingTab1.Dock = DockStyle.Fill;
            c1DockingTab1.Location = new Point(0, 31);
            c1DockingTab1.Name = "c1DockingTab1";
            c1DockingTab1.Size = new Size(1064, 542);
            c1DockingTab1.TabIndex = 3;
            // 
            // c1DockingTabPage1
            // 
            c1DockingTabPage1.Controls.Add(c1SplitContainer1);
            c1DockingTabPage1.Location = new Point(1, 27);
            c1DockingTabPage1.Name = "c1DockingTabPage1";
            c1DockingTabPage1.Size = new Size(1062, 514);
            c1DockingTabPage1.TabIndex = 0;
            c1DockingTabPage1.Text = "Основное";
            // 
            // tsRequest
            // 
            tsRequest.ImageScalingSize = new Size(24, 24);
            tsRequest.Items.AddRange(new ToolStripItem[] { tsRefresh, btnRevertStatus, btnStatusesToolStrip });
            tsRequest.Location = new Point(0, 0);
            tsRequest.Name = "tsRequest";
            tsRequest.Size = new Size(1064, 31);
            tsRequest.TabIndex = 2;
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
            btnRevertStatus.Size = new Size(104, 28);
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
            // lReserveDateTo
            // 
            lReserveDateTo.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            lReserveDateTo.AutoSize = true;
            lReserveDateTo.Location = new Point(623, 18);
            lReserveDateTo.Name = "lReserveDateTo";
            lReserveDateTo.Size = new Size(27, 21);
            lReserveDateTo.TabIndex = 6;
            lReserveDateTo.Text = "по";
            // 
            // dtReserveDateTo
            // 
            dtReserveDateTo.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            dtReserveDateTo.ButtonsSettings.UpDownButton.Visible = false;
            dtReserveDateTo.Calendar.MaxDate = new DateTime(2099, 12, 31, 23, 59, 0, 0);
            dtReserveDateTo.Calendar.MinDate = new DateTime(2000, 1, 1, 0, 0, 0, 0);
            dtReserveDateTo.DisplayFormat.FormatType = C1.Win.Input.FormatType.ShortDate;
            dtReserveDateTo.DisplayFormat.Inherit = C1.Win.Input.FormatInfoInheritProperties.CustomFormat | C1.Win.Input.FormatInfoInheritProperties.NullText | C1.Win.Input.FormatInfoInheritProperties.EmptyAsNull | C1.Win.Input.FormatInfoInheritProperties.TrimStart | C1.Win.Input.FormatInfoInheritProperties.TrimEnd | C1.Win.Input.FormatInfoInheritProperties.CalendarType;
            dtReserveDateTo.EditFormat.FormatType = C1.Win.Input.FormatType.ShortDate;
            dtReserveDateTo.EditFormat.Inherit = C1.Win.Input.FormatInfoInheritProperties.CustomFormat | C1.Win.Input.FormatInfoInheritProperties.NullText | C1.Win.Input.FormatInfoInheritProperties.EmptyAsNull | C1.Win.Input.FormatInfoInheritProperties.TrimStart | C1.Win.Input.FormatInfoInheritProperties.TrimEnd | C1.Win.Input.FormatInfoInheritProperties.CalendarType;
            dtReserveDateTo.FormatType = C1.Win.Input.FormatType.ShortDate;
            dtReserveDateTo.Location = new Point(654, 17);
            dtReserveDateTo.Name = "dtReserveDateTo";
            dtReserveDateTo.Size = new Size(100, 23);
            dtReserveDateTo.TabIndex = 7;
            // 
            // OrderReserveForm
            // 
            AutoScaleDimensions = new SizeF(7F, 15F);
            AutoScaleMode = AutoScaleMode.Font;
            ClientSize = new Size(1064, 573);
            Controls.Add(c1DockingTab1);
            Controls.Add(tsRequest);
            MinimumSize = new Size(1080, 555);
            Name = "OrderReserveForm";
            Text = "Ордер на бронь";
            ((System.ComponentModel.ISupportInitialize)c1SplitContainer1).EndInit();
            c1SplitContainer1.ResumeLayout(false);
            spHead.ResumeLayout(false);
            gbComment.ResumeLayout(false);
            gbComment.PerformLayout();
            gbBasic.ResumeLayout(false);
            gbBasic.PerformLayout();
            ((System.ComponentModel.ISupportInitialize)sbContract).EndInit();
            ((System.ComponentModel.ISupportInitialize)lBasic).EndInit();
            ((System.ComponentModel.ISupportInitialize)sbBasic).EndInit();
            ((System.ComponentModel.ISupportInitialize)lContract).EndInit();
            gbSenderRecipient.ResumeLayout(false);
            gbSenderRecipient.PerformLayout();
            ((System.ComponentModel.ISupportInitialize)lSender).EndInit();
            ((System.ComponentModel.ISupportInitialize)cddSender).EndInit();
            ((System.ComponentModel.ISupportInitialize)lRecipient).EndInit();
            ((System.ComponentModel.ISupportInitialize)cddRecipient).EndInit();
            ((System.ComponentModel.ISupportInitialize)lStockSender).EndInit();
            ((System.ComponentModel.ISupportInitialize)tbStockRecipient).EndInit();
            ((System.ComponentModel.ISupportInitialize)lStockRecipient).EndInit();
            ((System.ComponentModel.ISupportInitialize)tbStockSender).EndInit();
            gbOrderData.ResumeLayout(false);
            gbOrderData.PerformLayout();
            ((System.ComponentModel.ISupportInitialize)lOrderNo).EndInit();
            ((System.ComponentModel.ISupportInitialize)tbNo).EndInit();
            ((System.ComponentModel.ISupportInitialize)lOrderDate).EndInit();
            ((System.ComponentModel.ISupportInitialize)tbDate).EndInit();
            ((System.ComponentModel.ISupportInitialize)lReserveDateFrom).EndInit();
            ((System.ComponentModel.ISupportInitialize)dtReserveDateFrom).EndInit();
            spDetails.ResumeLayout(false);
            ((System.ComponentModel.ISupportInitialize)c1DockingTab1).EndInit();
            c1DockingTab1.ResumeLayout(false);
            c1DockingTabPage1.ResumeLayout(false);
            tsRequest.ResumeLayout(false);
            tsRequest.PerformLayout();
            ((System.ComponentModel.ISupportInitialize)lReserveDateTo).EndInit();
            ((System.ComponentModel.ISupportInitialize)dtReserveDateTo).EndInit();
            ResumeLayout(false);
            PerformLayout();
        }

        #endregion
        private C1.Win.SplitContainer.C1SplitContainer c1SplitContainer1;
        private C1.Win.SplitContainer.C1SplitterPanel spHead;
        private C1.Win.SplitContainer.C1SplitterPanel spDetails;
        private C1.Win.Command.C1DockingTab c1DockingTab1;
        private C1.Win.Command.C1DockingTabPage c1DockingTabPage1;
        private C1.Win.Calendar.C1DateEdit tbDate;
        private C1.Win.Input.C1Label lOrderDate;
        private C1.Win.Input.C1TextBox tbNo;
        private C1.Win.Input.C1Label lOrderNo;
        private C1.Win.Calendar.C1DateEdit dtReserveDateFrom;
        private Label lReserveDays;
        private C1.Win.Input.C1Label lReserveDateFrom;
        private C1.Win.Input.C1Label lSender;
        private C1.Win.Input.C1Label lRecipient;
        private Contragents.Components.CompanyDropDown cddSender;
        private GrpcWinForms.Controls.TreeBox.TreeBox tbStockSender;
        private C1.Win.Input.C1Label lStockSender;
        private Contragents.Components.CompanyDropDown cddRecipient;
        private SmartLib.Base.SmartBox.SmartBox sbBasic;
        private C1.Win.Input.C1Label lBasic;
        private GrpcWinForms.Controls.TreeBox.TreeBox tbStockRecipient;
        private C1.Win.Input.C1Label lStockRecipient;
        private C1.Win.Input.C1Label lContract;
        private GroupBox gbSenderRecipient;
        private GroupBox gbOrderData;
        private GroupBox gbBasic;
        private Contracts.Forms.Controls.SumContractControl sumContractControl1;
        private Button btnCancel;
        private Button btnApply;
        private GroupBox gbComment;
        private TextBox tbComment;
        private Button btnOk;
        private Controls.ProductsGrid productsGrid1;
        private SmartLib.Base.SmartBox.SmartBox sbContract;
        private ToolStrip tsRequest;
        private ToolStripButton tsRefresh;
        private ToolStripButton btnStatusesToolStrip;
        private ToolStripButton btnRevertStatus;
        private C1.Win.Input.C1Label lReserveDateTo;
        private C1.Win.Calendar.C1DateEdit dtReserveDateTo;
    }
}