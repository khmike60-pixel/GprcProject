namespace GrpcWinForms.Objects.WhDocuments.WhDocumentView.Forms
{
    partial class OrderOutputForm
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
            System.ComponentModel.ComponentResourceManager resources = new System.ComponentModel.ComponentResourceManager(typeof(OrderOutputForm));
            GrpcCommonNet.Library.Common.Contragent contragent1 = new GrpcCommonNet.Library.Common.Contragent();
            GrpcCommonNet.Library.Common.Contragent contragent2 = new GrpcCommonNet.Library.Common.Contragent();
            toolStrip1 = new ToolStrip();
            NewToolStripButton = new ToolStripButton();
            DoubleToolStripButton = new ToolStripButton();
            EditToolStripButton = new ToolStripButton();
            DeleteToolStripButton = new ToolStripButton();
            RefreshToolStripButton = new ToolStripButton();
            toolStripSeparator1 = new ToolStripSeparator();
            c1SplitContainer1 = new C1.Win.SplitContainer.C1SplitContainer();
            spHead = new C1.Win.SplitContainer.C1SplitterPanel();
            btnOk = new Button();
            btnCancel = new Button();
            sumContractControl1 = new GrpcWinForms.Objects.Contracts.Forms.Controls.SumContractControl();
            gbBasic = new GroupBox();
            lBasic = new C1.Win.Input.C1Label();
            sbBasic = new SmartLib.Base.SmartBox.SmartBox(components);
            c1TextBox1 = new C1.Win.Input.C1TextBox();
            lContract = new C1.Win.Input.C1Label();
            gbSenderRecipient = new GroupBox();
            lSender = new C1.Win.Input.C1Label();
            companyDropDown1 = new GrpcWinForms.Objects.Contragents.Components.CompanyDropDown(components);
            lRecipient = new C1.Win.Input.C1Label();
            cbContragentType = new C1.Win.Input.C1ComboBox();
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
            c1DockingTab1 = new C1.Win.Command.C1DockingTab();
            c1DockingTabPage1 = new C1.Win.Command.C1DockingTabPage();
            productsGrid1 = new GrpcWinForms.Objects.WhDocuments.WhDocumentView.Controls.ProductsGrid();
            toolStrip1.SuspendLayout();
            ((System.ComponentModel.ISupportInitialize)c1SplitContainer1).BeginInit();
            c1SplitContainer1.SuspendLayout();
            spHead.SuspendLayout();
            gbBasic.SuspendLayout();
            ((System.ComponentModel.ISupportInitialize)lBasic).BeginInit();
            ((System.ComponentModel.ISupportInitialize)sbBasic).BeginInit();
            ((System.ComponentModel.ISupportInitialize)c1TextBox1).BeginInit();
            ((System.ComponentModel.ISupportInitialize)lContract).BeginInit();
            gbSenderRecipient.SuspendLayout();
            ((System.ComponentModel.ISupportInitialize)lSender).BeginInit();
            ((System.ComponentModel.ISupportInitialize)companyDropDown1).BeginInit();
            ((System.ComponentModel.ISupportInitialize)lRecipient).BeginInit();
            ((System.ComponentModel.ISupportInitialize)cbContragentType).BeginInit();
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
            SuspendLayout();
            // 
            // toolStrip1
            // 
            toolStrip1.ImageScalingSize = new Size(24, 24);
            toolStrip1.Items.AddRange(new ToolStripItem[] { NewToolStripButton, DoubleToolStripButton, EditToolStripButton, DeleteToolStripButton, RefreshToolStripButton, toolStripSeparator1 });
            toolStrip1.Location = new Point(0, 0);
            toolStrip1.Name = "toolStrip1";
            toolStrip1.Size = new Size(1030, 31);
            toolStrip1.TabIndex = 1;
            toolStrip1.Text = "toolStrip1";
            // 
            // NewToolStripButton
            // 
            NewToolStripButton.DisplayStyle = ToolStripItemDisplayStyle.Image;
            NewToolStripButton.Image = Properties.Resources.icons8_документ_50;
            NewToolStripButton.ImageTransparentColor = Color.Magenta;
            NewToolStripButton.Name = "NewToolStripButton";
            NewToolStripButton.Size = new Size(28, 28);
            NewToolStripButton.Text = "Новый";
            // 
            // DoubleToolStripButton
            // 
            DoubleToolStripButton.DisplayStyle = ToolStripItemDisplayStyle.Image;
            DoubleToolStripButton.Enabled = false;
            DoubleToolStripButton.Image = Properties.Resources.icons8_скопировать_50;
            DoubleToolStripButton.ImageTransparentColor = Color.Magenta;
            DoubleToolStripButton.Name = "DoubleToolStripButton";
            DoubleToolStripButton.Size = new Size(28, 28);
            DoubleToolStripButton.Text = "Дублировать";
            // 
            // EditToolStripButton
            // 
            EditToolStripButton.DisplayStyle = ToolStripItemDisplayStyle.Image;
            EditToolStripButton.Image = Properties.Resources.icons8_редактирование_файла_50;
            EditToolStripButton.ImageTransparentColor = Color.Magenta;
            EditToolStripButton.Name = "EditToolStripButton";
            EditToolStripButton.Size = new Size(28, 28);
            EditToolStripButton.Text = "Редактировать";
            // 
            // DeleteToolStripButton
            // 
            DeleteToolStripButton.DisplayStyle = ToolStripItemDisplayStyle.Image;
            DeleteToolStripButton.Image = Properties.Resources.icons8_удалить_файл_50;
            DeleteToolStripButton.ImageTransparentColor = Color.Magenta;
            DeleteToolStripButton.Name = "DeleteToolStripButton";
            DeleteToolStripButton.Size = new Size(28, 28);
            DeleteToolStripButton.Text = "Удалить";
            // 
            // RefreshToolStripButton
            // 
            RefreshToolStripButton.Alignment = ToolStripItemAlignment.Right;
            RefreshToolStripButton.Image = Properties.Resources.icons8_refresh_50;
            RefreshToolStripButton.ImageTransparentColor = Color.Magenta;
            RefreshToolStripButton.Name = "RefreshToolStripButton";
            RefreshToolStripButton.Size = new Size(89, 28);
            RefreshToolStripButton.Text = "Обновить";
            // 
            // toolStripSeparator1
            // 
            toolStripSeparator1.Name = "toolStripSeparator1";
            toolStripSeparator1.Size = new Size(6, 31);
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
            c1SplitContainer1.Size = new Size(1028, 457);
            c1SplitContainer1.TabIndex = 2;
            // 
            // spHead
            // 
            spHead.Collapsible = true;
            spHead.Controls.Add(btnOk);
            spHead.Controls.Add(btnCancel);
            spHead.Controls.Add(sumContractControl1);
            spHead.Controls.Add(gbBasic);
            spHead.Controls.Add(gbSenderRecipient);
            spHead.Controls.Add(gbOrderData);
            spHead.Height = 233;
            spHead.Location = new Point(0, 21);
            spHead.MinHeight = 233;
            spHead.Name = "spHead";
            spHead.Size = new Size(1028, 205);
            spHead.SizeRatio = 51.435D;
            spHead.TabIndex = 0;
            spHead.Text = "Заголовок";
            // 
            // btnOk
            // 
            btnOk.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            btnOk.Location = new Point(861, 168);
            btnOk.Name = "btnOk";
            btnOk.Size = new Size(75, 23);
            btnOk.TabIndex = 24;
            btnOk.Text = "Ok";
            btnOk.UseVisualStyleBackColor = true;
            // 
            // btnCancel
            // 
            btnCancel.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            btnCancel.Location = new Point(942, 169);
            btnCancel.Name = "btnCancel";
            btnCancel.Size = new Size(75, 23);
            btnCancel.TabIndex = 23;
            btnCancel.Text = "Cancel";
            btnCancel.UseVisualStyleBackColor = true;
            // 
            // sumContractControl1
            // 
            sumContractControl1.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            sumContractControl1.Location = new Point(743, 12);
            sumContractControl1.MinimumSize = new Size(277, 136);
            sumContractControl1.Name = "sumContractControl1";
            sumContractControl1.ReadOnly = false;
            sumContractControl1.Size = new Size(277, 136);
            sumContractControl1.TabIndex = 22;
            // 
            // gbBasic
            // 
            gbBasic.Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right;
            gbBasic.Controls.Add(lBasic);
            gbBasic.Controls.Add(sbBasic);
            gbBasic.Controls.Add(c1TextBox1);
            gbBasic.Controls.Add(lContract);
            gbBasic.Location = new Point(11, 150);
            gbBasic.MinimumSize = new Size(726, 52);
            gbBasic.Name = "gbBasic";
            gbBasic.Size = new Size(726, 52);
            gbBasic.TabIndex = 21;
            gbBasic.TabStop = false;
            gbBasic.Text = "Основание";
            // 
            // lBasic
            // 
            lBasic.Location = new Point(4, 19);
            lBasic.Name = "lBasic";
            lBasic.Size = new Size(115, 21);
            lBasic.TabIndex = 15;
            lBasic.Text = "Основание:";
            lBasic.TextAlign = ContentAlignment.MiddleRight;
            // 
            // sbBasic
            // 
            sbBasic.Location = new Point(124, 18);
            sbBasic.Name = "sbBasic";
            sbBasic.Placeholder = "Заявка от даты";
            sbBasic.Size = new Size(314, 23);
            sbBasic.TabIndex = 16;
            sbBasic.Value = "";
            // 
            // c1TextBox1
            // 
            c1TextBox1.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            c1TextBox1.Location = new Point(541, 18);
            c1TextBox1.Name = "c1TextBox1";
            c1TextBox1.Placeholder = "Контракт от даты";
            c1TextBox1.ReadOnly = true;
            c1TextBox1.Size = new Size(177, 23);
            c1TextBox1.TabIndex = 18;
            c1TextBox1.Value = "";
            // 
            // lContract
            // 
            lContract.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            lContract.Location = new Point(440, 19);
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
            gbSenderRecipient.Controls.Add(companyDropDown1);
            gbSenderRecipient.Controls.Add(lRecipient);
            gbSenderRecipient.Controls.Add(cbContragentType);
            gbSenderRecipient.Controls.Add(cddRecipient);
            gbSenderRecipient.Controls.Add(lStockSender);
            gbSenderRecipient.Controls.Add(tbStockRecipient);
            gbSenderRecipient.Controls.Add(lStockRecipient);
            gbSenderRecipient.Controls.Add(tbStockSender);
            gbSenderRecipient.Location = new Point(11, 67);
            gbSenderRecipient.MinimumSize = new Size(726, 79);
            gbSenderRecipient.Name = "gbSenderRecipient";
            gbSenderRecipient.Size = new Size(726, 79);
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
            // companyDropDown1
            // 
            companyDropDown1.Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right;
            companyDropDown1.ButtonsSettings.CustomButton.Icon = new C1.Framework.C1BitmapIcon(null, new Size(16, 16), Color.Transparent, (Image)resources.GetObject("companyDropDown1.ButtonsSettings.CustomButton.Icon"));
            companyDropDown1.ButtonsSettings.CustomButton.Visible = true;
            companyDropDown1.DropDownAlign = C1.Framework.DropDownAlignment.Left;
            companyDropDown1.DropDownWidth = 300;
            companyDropDown1.GetDataSourceFunc = null;
            companyDropDown1.Location = new Point(124, 16);
            companyDropDown1.Name = "companyDropDown1";
            companyDropDown1.Placeholder = "Своя организация";
            contragent1.CountryId = 0;
            contragent1.CountrySymbol = "";
            contragent1.Entity = null;
            contragent1.Id = 0;
            contragent1.Name = "";
            contragent1.Person = null;
            contragent1.Prefix = "";
            contragent1.Taxno = "";
            contragent1.Type = GrpcCommonNet.Library.Common.ContragentType.Entity;
            companyDropDown1.SelectedCompany = contragent1;
            companyDropDown1.Size = new Size(314, 23);
            companyDropDown1.TabIndex = 7;
            companyDropDown1.Value = "";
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
            // cbContragentType
            // 
            cbContragentType.Location = new Point(124, 45);
            cbContragentType.Name = "cbContragentType";
            cbContragentType.Placeholder = "Тип получ.";
            cbContragentType.Size = new Size(83, 23);
            cbContragentType.TabIndex = 10;
            cbContragentType.Value = "";
            // 
            // cddRecipient
            // 
            cddRecipient.Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right;
            cddRecipient.ButtonsSettings.CustomButton.Icon = new C1.Framework.C1BitmapIcon(null, new Size(16, 16), Color.Transparent, (Image)resources.GetObject("cddRecipient.ButtonsSettings.CustomButton.Icon"));
            cddRecipient.ButtonsSettings.CustomButton.Visible = true;
            cddRecipient.DropDownAlign = C1.Framework.DropDownAlignment.Left;
            cddRecipient.DropDownWidth = 300;
            cddRecipient.GetDataSourceFunc = null;
            cddRecipient.Location = new Point(213, 45);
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
            cddRecipient.Size = new Size(225, 23);
            cddRecipient.TabIndex = 12;
            cddRecipient.Value = "";
            // 
            // lStockSender
            // 
            lStockSender.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            lStockSender.Location = new Point(440, 17);
            lStockSender.Name = "lStockSender";
            lStockSender.Size = new Size(99, 21);
            lStockSender.TabIndex = 8;
            lStockSender.Text = "Склад  отпр.:";
            lStockSender.TextAlign = ContentAlignment.MiddleRight;
            // 
            // tbStockRecipient
            // 
            tbStockRecipient.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            tbStockRecipient.Location = new Point(542, 45);
            tbStockRecipient.Name = "tbStockRecipient";
            tbStockRecipient.Placeholder = "Склад / место получателя";
            tbStockRecipient.Size = new Size(177, 23);
            tbStockRecipient.TabIndex = 14;
            tbStockRecipient.Value = "";
            // 
            // lStockRecipient
            // 
            lStockRecipient.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            lStockRecipient.Location = new Point(440, 46);
            lStockRecipient.Name = "lStockRecipient";
            lStockRecipient.Size = new Size(99, 21);
            lStockRecipient.TabIndex = 13;
            lStockRecipient.Text = "Склад  получ.:";
            lStockRecipient.TextAlign = ContentAlignment.MiddleRight;
            // 
            // tbStockSender
            // 
            tbStockSender.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            tbStockSender.Location = new Point(542, 16);
            tbStockSender.Name = "tbStockSender";
            tbStockSender.Placeholder = "Склад / место отправителя ";
            tbStockSender.Size = new Size(177, 23);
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
            gbOrderData.Size = new Size(726, 52);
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
            tbNo.Location = new Point(124, 18);
            tbNo.Name = "tbNo";
            tbNo.Size = new Size(83, 23);
            tbNo.TabIndex = 1;
            tbNo.Value = "";
            // 
            // lOrderDate
            // 
            lOrderDate.AutoSize = true;
            lOrderDate.Location = new Point(216, 18);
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
            tbDate.EditFormat.FormatType = C1.Win.Input.FormatType.ShortDate;
            tbDate.FormatType = C1.Win.Input.FormatType.ShortDate;
            tbDate.Location = new Point(324, 18);
            tbDate.Name = "tbDate";
            tbDate.Size = new Size(100, 23);
            tbDate.TabIndex = 3;
            // 
            // lDateOperation
            // 
            lDateOperation.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            lDateOperation.AutoSize = true;
            lDateOperation.Location = new Point(476, 18);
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
            tbDateOperation.Location = new Point(588, 17);
            tbDateOperation.Name = "tbDateOperation";
            tbDateOperation.Size = new Size(130, 23);
            tbDateOperation.TabIndex = 5;
            // 
            // spDetails
            // 
            spDetails.Controls.Add(productsGrid1);
            spDetails.Height = 220;
            spDetails.Location = new Point(0, 258);
            spDetails.Name = "spDetails";
            spDetails.Size = new Size(1028, 199);
            spDetails.TabIndex = 1;
            spDetails.Text = "Товары, работы, услуги";
            // 
            // c1DockingTab1
            // 
            c1DockingTab1.Controls.Add(c1DockingTabPage1);
            c1DockingTab1.Dock = DockStyle.Fill;
            c1DockingTab1.Location = new Point(0, 31);
            c1DockingTab1.Name = "c1DockingTab1";
            c1DockingTab1.Size = new Size(1030, 485);
            c1DockingTab1.TabIndex = 3;
            // 
            // c1DockingTabPage1
            // 
            c1DockingTabPage1.Controls.Add(c1SplitContainer1);
            c1DockingTabPage1.Location = new Point(1, 27);
            c1DockingTabPage1.Name = "c1DockingTabPage1";
            c1DockingTabPage1.Size = new Size(1028, 457);
            c1DockingTabPage1.TabIndex = 0;
            c1DockingTabPage1.Text = "Основное";
            // 
            // productsGrid1
            // 
            productsGrid1.Dock = DockStyle.Fill;
            productsGrid1.Location = new Point(0, 0);
            productsGrid1.Name = "productsGrid1";
            productsGrid1.Size = new Size(1028, 199);
            productsGrid1.TabIndex = 0;
            // 
            // OrderOutputForm
            // 
            AutoScaleDimensions = new SizeF(7F, 15F);
            AutoScaleMode = AutoScaleMode.Font;
            ClientSize = new Size(1030, 516);
            Controls.Add(c1DockingTab1);
            Controls.Add(toolStrip1);
            MinimumSize = new Size(1046, 555);
            Name = "OrderOutputForm";
            Text = "Расходный документ";
            toolStrip1.ResumeLayout(false);
            toolStrip1.PerformLayout();
            ((System.ComponentModel.ISupportInitialize)c1SplitContainer1).EndInit();
            c1SplitContainer1.ResumeLayout(false);
            spHead.ResumeLayout(false);
            gbBasic.ResumeLayout(false);
            gbBasic.PerformLayout();
            ((System.ComponentModel.ISupportInitialize)lBasic).EndInit();
            ((System.ComponentModel.ISupportInitialize)sbBasic).EndInit();
            ((System.ComponentModel.ISupportInitialize)c1TextBox1).EndInit();
            ((System.ComponentModel.ISupportInitialize)lContract).EndInit();
            gbSenderRecipient.ResumeLayout(false);
            gbSenderRecipient.PerformLayout();
            ((System.ComponentModel.ISupportInitialize)lSender).EndInit();
            ((System.ComponentModel.ISupportInitialize)companyDropDown1).EndInit();
            ((System.ComponentModel.ISupportInitialize)lRecipient).EndInit();
            ((System.ComponentModel.ISupportInitialize)cbContragentType).EndInit();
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
            ResumeLayout(false);
            PerformLayout();
        }

        #endregion

        private ToolStrip toolStrip1;
        private ToolStripButton NewToolStripButton;
        private ToolStripButton DoubleToolStripButton;
        private ToolStripButton EditToolStripButton;
        private ToolStripButton DeleteToolStripButton;
        private ToolStripButton RefreshToolStripButton;
        private ToolStripSeparator toolStripSeparator1;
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
        private C1.Win.Input.C1ComboBox cbContragentType;
        private C1.Win.Input.C1Label lRecipient;
        private Contragents.Components.CompanyDropDown companyDropDown1;
        private GrpcWinForms.Controls.TreeBox.TreeBox tbStockSender;
        private C1.Win.Input.C1Label lStockSender;
        private Contragents.Components.CompanyDropDown cddRecipient;
        private SmartLib.Base.SmartBox.SmartBox sbBasic;
        private C1.Win.Input.C1Label lBasic;
        private GrpcWinForms.Controls.TreeBox.TreeBox tbStockRecipient;
        private C1.Win.Input.C1Label lStockRecipient;
        private C1.Win.Input.C1TextBox c1TextBox1;
        private C1.Win.Input.C1Label lContract;
        private GroupBox gbSenderRecipient;
        private GroupBox gbOrderData;
        private GroupBox gbBasic;
        private Contracts.Forms.Controls.SumContractControl sumContractControl1;
        private Button btnCancel;
        private Button btnOk;
        private Controls.ProductsGrid productsGrid1;
    }
}