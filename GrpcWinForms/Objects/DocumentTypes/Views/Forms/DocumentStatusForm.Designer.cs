namespace GrpcWinForms.Objects.DocumentTypes.Views.Forms
{
    partial class DocumentStatusForm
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
            labelName = new Label();
            textBoxName = new TextBox();
            labelShort = new Label();
            textBoxShort = new TextBox();
            labelOrder = new Label();
            numericUpDownOrder = new NumericUpDown();
            labelCode = new Label();
            comboBoxCode = new ComboBox();
            buttonOk = new Button();
            buttonCancel = new Button();
            ((System.ComponentModel.ISupportInitialize)numericUpDownOrder).BeginInit();
            SuspendLayout();
            // 
            // labelName
            // 
            labelName.AutoSize = true;
            labelName.Location = new Point(12, 15);
            labelName.Name = "labelName";
            labelName.Size = new Size(95, 15);
            labelName.TabIndex = 0;
            labelName.Text = "Наименование:";
            // 
            // textBoxName
            // 
            textBoxName.Location = new Point(150, 12);
            textBoxName.MaxLength = 100;
            textBoxName.Name = "textBoxName";
            textBoxName.Size = new Size(238, 23);
            textBoxName.TabIndex = 1;
            // 
            // labelShort
            // 
            labelShort.AutoSize = true;
            labelShort.Location = new Point(12, 48);
            labelShort.Name = "labelShort";
            labelShort.Size = new Size(132, 15);
            labelShort.TabIndex = 2;
            labelShort.Text = "Краткое наименование:";
            // 
            // textBoxShort
            // 
            textBoxShort.Location = new Point(150, 45);
            textBoxShort.MaxLength = 20;
            textBoxShort.Name = "textBoxShort";
            textBoxShort.Size = new Size(238, 23);
            textBoxShort.TabIndex = 3;
            // 
            // labelOrder
            // 
            labelOrder.AutoSize = true;
            labelOrder.Location = new Point(12, 81);
            labelOrder.Name = "labelOrder";
            labelOrder.Size = new Size(55, 15);
            labelOrder.TabIndex = 4;
            labelOrder.Text = "Порядок:";
            // 
            // numericUpDownOrder
            // 
            numericUpDownOrder.Location = new Point(150, 78);
            numericUpDownOrder.Maximum = new decimal(new int[] { 100000, 0, 0, 0 });
            numericUpDownOrder.Minimum = new decimal(new int[] { 100000, 0, 0, int.MinValue });
            numericUpDownOrder.Name = "numericUpDownOrder";
            numericUpDownOrder.Size = new Size(80, 23);
            numericUpDownOrder.TabIndex = 5;
            // 
            // labelCode
            // 
            labelCode.AutoSize = true;
            labelCode.Location = new Point(12, 114);
            labelCode.Name = "labelCode";
            labelCode.Size = new Size(66, 15);
            labelCode.TabIndex = 6;
            labelCode.Text = "Категория:";
            // 
            // comboBoxCode
            // 
            comboBoxCode.DropDownStyle = ComboBoxStyle.DropDownList;
            comboBoxCode.Location = new Point(150, 111);
            comboBoxCode.Name = "comboBoxCode";
            comboBoxCode.Size = new Size(238, 23);
            comboBoxCode.TabIndex = 7;
            // 
            // buttonOk
            // 
            buttonOk.Location = new Point(222, 158);
            buttonOk.Name = "buttonOk";
            buttonOk.Size = new Size(80, 27);
            buttonOk.TabIndex = 8;
            buttonOk.Text = "OK";
            buttonOk.UseVisualStyleBackColor = true;
            buttonOk.Click += buttonOk_Click;
            // 
            // buttonCancel
            // 
            buttonCancel.DialogResult = DialogResult.Cancel;
            buttonCancel.Location = new Point(308, 158);
            buttonCancel.Name = "buttonCancel";
            buttonCancel.Size = new Size(80, 27);
            buttonCancel.TabIndex = 9;
            buttonCancel.Text = "Отмена";
            buttonCancel.UseVisualStyleBackColor = true;
            buttonCancel.Click += buttonCancel_Click;
            // 
            // DocumentStatusForm
            // 
            AcceptButton = buttonOk;
            AutoScaleDimensions = new SizeF(7F, 15F);
            AutoScaleMode = AutoScaleMode.Font;
            CancelButton = buttonCancel;
            ClientSize = new Size(400, 200);
            Controls.Add(buttonCancel);
            Controls.Add(buttonOk);
            Controls.Add(comboBoxCode);
            Controls.Add(labelCode);
            Controls.Add(numericUpDownOrder);
            Controls.Add(labelOrder);
            Controls.Add(textBoxShort);
            Controls.Add(labelShort);
            Controls.Add(textBoxName);
            Controls.Add(labelName);
            FormBorderStyle = FormBorderStyle.FixedDialog;
            MaximizeBox = false;
            MinimizeBox = false;
            Name = "DocumentStatusForm";
            ShowInTaskbar = false;
            StartPosition = FormStartPosition.CenterParent;
            Text = "Статус";
            Load += DocumentStatusForm_Load;
            ((System.ComponentModel.ISupportInitialize)numericUpDownOrder).EndInit();
            ResumeLayout(false);
            PerformLayout();
        }

        #endregion

        private Label labelName;
        private TextBox textBoxName;
        private Label labelShort;
        private TextBox textBoxShort;
        private Label labelOrder;
        private NumericUpDown numericUpDownOrder;
        private Label labelCode;
        private ComboBox comboBoxCode;
        private Button buttonOk;
        private Button buttonCancel;
    }
}
