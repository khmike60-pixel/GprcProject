namespace GrpcWinForms.Objects.WhDocuments.WhDocumentView.Forms
{
    partial class OrderTransferOutForm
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
            System.ComponentModel.ComponentResourceManager resources = new System.ComponentModel.ComponentResourceManager(typeof(OrderTransferOutForm));
            GrpcCommonNet.Library.Common.Contragent contragent1 = new GrpcCommonNet.Library.Common.Contragent();
            GrpcCommonNet.Library.Common.Contragent contragent2 = new GrpcCommonNet.Library.Common.Contragent();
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
            lDateOperation = new C1.Win.Input.C1Label();
            tbDateOperation = new C1.Win.Calendar.C1DateEdit();
            spDetails = new C1.Win.SplitContainer.C1SplitterPanel();
            productsGrid1 = new GrpcWinForms.Objects.WhDocuments.WhDocumentView.Controls.ProductsGrid();
            c1DockingTab1 = new C1.Win.Command.C1DockingTab();
            c1DockingTabPage1 = new C1.Win.Command.C1DockingTabPage();
            tsRequest = new ToolStrip();
            tsRefresh = new ToolStripButton();
            btnStatusesToolStrip = new ToolStripButton();
            btnRevertStatus = new ToolStripButton();
            lViaContragent = new Label();
            personViaContragent = new GrpcWinForms.Controls.PersonDropDown.PersonDropDown(components);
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
            ((System.ComponentModel.ISupportInitialize)lDateOperation).BeginInit();
            ((System.ComponentModel.ISupportInitialize)tbDateOperation).BeginInit();
            spDetails.SuspendLayout();
            ((System.ComponentModel.ISupportInitialize)c1DockingTab1).BeginInit();
            c1DockingTab1.SuspendLayout();
            c1DockingTabPage1.SuspendLayout();
            tsRequest.SuspendLayout();
            ((System.ComponentModel.ISupportInitialize)personViaContragent).BeginInit();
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
            gbBasic.Controls.Add(personViaContragent);
            gbBasic.Controls.Add(lViaContragent);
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
            lBasic.TabIndex = 15;
            lBasic.Text = "Заявка:";
            lBasic.TextAlign = ContentAlignment.MiddleRight;
            // 
            // sbBasic
            // 
            sbBasic.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            sbBasic.Location = new Point(520, 19);
            sbBasic.Name = "sbBasic";
            sbBasic.Placeholder = "Заявка от даты";
            sbBasic.Size = new Size(232, 23);
            sbBasic.TabIndex = 16;
            sbBasic.Value = "";
            // 
            // lContract
            // 
            lContract.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            lContract.Location = new Point(20, 20);
            lContract.Name = "lContract";
            lContract.Size = new Size(99, 21);
            lContract.TabIndex = 17;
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
            lSender.TabIndex = 6;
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
            contragent1.CountryId = 0;
            contragent1.CountrySymbol = "";
            contragent1.Entity = null;
            contragent1.Id = 0;
            contragent1.Name = "";
            contragent1.Person = null;
            contragent1.Prefix = "";
            contragent1.Taxno = "";
            contragent1.Type = GrpcCommonNet.Library.Common.ContragentType.Entity;
            cddSender.SelectedCompany = contragent1;
            cddSender.Size = new Size(309, 23);
            cddSender.TabIndex = 7;
            cddSender.Value = "";
            // 
            // lRecipient
            // 
            lRecipient.Location = new Point(4, 46);
            lRecipient.Name = "lRecipient";
            lRecipient.Size = new Size(115, 21);
            lRecipient.TabIndex = 10;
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
            contragent2.CountryId = 0;
            contragent2.CountrySymbol = "";
            contragent2.Entity = null;
            contragent2.Id = 0;
            contragent2.Name = "";
            contragent2.Person = null;
            contragent2.Prefix = "";
            contragent2.Taxno = "";
            contragent2.Type = GrpcCommonNet.Library.Common.ContragentType.Entity;
            cddRecipient.SelectedCompany = contragent2;
            cddRecipient.Size = new Size(308, 23);
            cddRecipient.TabIndex = 11;
            cddRecipient.Value = "";
            // 
            // lStockSender
            // 
            lStockSender.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            lStockSender.Location = new Point(444, 17);
            lStockSender.Name = "lStockSender";
            lStockSender.Size = new Size(70, 21);
            lStockSender.TabIndex = 8;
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
            tbStockRecipient.TabIndex = 13;
            tbStockRecipient.Value = "";
            // 
            // lStockRecipient
            // 
            lStockRecipient.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            lStockRecipient.Location = new Point(444, 46);
            lStockRecipient.Name = "lStockRecipient";
            lStockRecipient.Size = new Size(70, 21);
            lStockRecipient.TabIndex = 12;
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
            tbStockSender.TabIndex = 9;
            tbStockSender.Value = "";
            // 
            // gbOrderData
            // 
            gbOrderData.Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right;
            gbOrderData.Controls.Add(lOrderNo);
            gbOrderData.Controls.Add(tbNo);
            gbOrderData.Controls.Add(lOrderDate);
            gbOrderData.Controls.Add(tbDate);
            gbOrderData.Controls.Add(lDateOperation);
            gbOrderData.Controls.Add(tbDateOperation);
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
            lOrderDate.Location = new Point(225, 18);
            lOrderDate.Name = "lOrderDate";
            lOrderDate.Size = new Size(102, 21);
            lOrderDate.TabIndex = 2;
            lOrderDate.Text = "Дата документа:";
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
            tbDate.Location = new Point(333, 17);
            tbDate.Name = "tbDate";
            tbDate.Size = new Size(100, 23);
            tbDate.TabIndex = 3;
            // 
            // lDateOperation
            // 
            lDateOperation.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            lDateOperation.AutoSize = true;
            lDateOperation.Location = new Point(510, 18);
            lDateOperation.Name = "lDateOperation";
            lDateOperation.Size = new Size(98, 21);
            lDateOperation.TabIndex = 4;
            lDateOperation.Text = "Дата операции:";
            // 
            // tbDateOperation
            // 
            tbDateOperation.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            tbDateOperation.ButtonsSettings.UpDownButton.Visible = false;
            tbDateOperation.Calendar.MaxDate = new DateTime(2099, 12, 31, 23, 59, 0, 0);
            tbDateOperation.Calendar.MinDate = new DateTime(2000, 1, 1, 0, 0, 0, 0);
            tbDateOperation.CustomFormat = "dd.MM.yyyy HH:mm";
            tbDateOperation.FormatType = C1.Win.Input.FormatType.CustomFormat;
            tbDateOperation.Location = new Point(622, 17);
            tbDateOperation.Name = "tbDateOperation";
            tbDateOperation.Size = new Size(130, 23);
            tbDateOperation.TabIndex = 5;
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
            // lViaContragent
            // 
            lViaContragent.AutoSize = true;
            lViaContragent.Location = new Point(49, 52);
            lViaContragent.Name = "lViaContragent";
            lViaContragent.Size = new Size(70, 15);
            lViaContragent.TabIndex = 18;
            lViaContragent.Text = "Через кого:";
            // 
            // personViaContragent
            // 
            personViaContragent.ButtonsSettings.CustomButton.Icon = new C1.Framework.C1BitmapIcon(null, new Size(16, 16), Color.Transparent, Properties.Resources.icons8_multiply_16);
            personViaContragent.ButtonsSettings.CustomButton.Visible = true;
            personViaContragent.Location = new Point(125, 48);
            personViaContragent.Name = "personViaContragent";
            personViaContragent.Size = new Size(308, 23);
            personViaContragent.TabIndex = 19;
            personViaContragent.Value = "";
            // 
            // OrderTransferOutForm
            // 
            AutoScaleDimensions = new SizeF(7F, 15F);
            AutoScaleMode = AutoScaleMode.Font;
            ClientSize = new Size(1064, 573);
            Controls.Add(c1DockingTab1);
            Controls.Add(tsRequest);
            MinimumSize = new Size(1080, 555);
            Name = "OrderTransferOutForm";
            Text = "Отгрузка на другой склад";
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
            ((System.ComponentModel.ISupportInitialize)lDateOperation).EndInit();
            ((System.ComponentModel.ISupportInitialize)tbDateOperation).EndInit();
            spDetails.ResumeLayout(false);
            ((System.ComponentModel.ISupportInitialize)c1DockingTab1).EndInit();
            c1DockingTab1.ResumeLayout(false);
            c1DockingTabPage1.ResumeLayout(false);
            tsRequest.ResumeLayout(false);
            tsRequest.PerformLayout();
            ((System.ComponentModel.ISupportInitialize)personViaContragent).EndInit();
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
        private C1.Win.Calendar.C1DateEdit tbDateOperation;
        private C1.Win.Input.C1Label lDateOperation;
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
        private Label lViaContragent;
        private GrpcWinForms.Controls.PersonDropDown.PersonDropDown personViaContragent;
    }
}