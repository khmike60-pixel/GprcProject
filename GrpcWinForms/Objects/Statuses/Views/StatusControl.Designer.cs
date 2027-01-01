namespace GrpcWinForms.Objects.Statuses.Views
{
    partial class StatusControl
    {
        /// <summary> 
        /// Обязательная переменная конструктора.
        /// </summary>
        private System.ComponentModel.IContainer components = null;

        /// <summary> 
        /// Освободить все используемые ресурсы.
        /// </summary>
        /// <param name="disposing">истинно, если управляемый ресурс должен быть удален; иначе ложно.</param>
        protected override void Dispose(bool disposing)
        {
            if (disposing && (components != null))
            {
                components.Dispose();
            }
            base.Dispose(disposing);
        }

        #region Код, автоматически созданный конструктором компонентов

        /// <summary> 
        /// Требуемый метод для поддержки конструктора — не изменяйте 
        /// содержимое этого метода с помощью редактора кода.
        /// </summary>
        private void InitializeComponent()
        {
            lNameStatus = new C1.Win.Input.C1Label();
            chkSelected = new C1.Win.Input.C1CheckBox();
            dtSelected = new C1.Win.Calendar.C1DateEdit();
            dtAuditInfo = new C1.Win.Calendar.C1DateEdit();
            ((System.ComponentModel.ISupportInitialize)lNameStatus).BeginInit();
            ((System.ComponentModel.ISupportInitialize)chkSelected).BeginInit();
            ((System.ComponentModel.ISupportInitialize)dtSelected).BeginInit();
            ((System.ComponentModel.ISupportInitialize)dtAuditInfo).BeginInit();
            SuspendLayout();
            // 
            // lNameStatus
            // 
            lNameStatus.Location = new Point(3, 5);
            lNameStatus.Name = "lNameStatus";
            lNameStatus.Size = new Size(167, 21);
            lNameStatus.TabIndex = 0;
            lNameStatus.Text = "Новый";
            // 
            // chkSelected
            // 
            chkSelected.Location = new Point(138, 3);
            chkSelected.Name = "chkSelected";
            chkSelected.Size = new Size(61, 24);
            chkSelected.TabIndex = 1;
            chkSelected.Text = "ААА";
            // 
            // dtSelected
            // 
            dtSelected.ButtonsSettings.UpDownButton.Visible = false;
            dtSelected.DisplayFormat.FormatType = C1.Win.Input.FormatType.ShortDateShortTime;
            dtSelected.DisplayFormat.Inherit = C1.Win.Input.FormatInfoInheritProperties.CustomFormat | C1.Win.Input.FormatInfoInheritProperties.NullText | C1.Win.Input.FormatInfoInheritProperties.EmptyAsNull | C1.Win.Input.FormatInfoInheritProperties.TrimStart | C1.Win.Input.FormatInfoInheritProperties.TrimEnd | C1.Win.Input.FormatInfoInheritProperties.CalendarType;
            dtSelected.FormatType = C1.Win.Input.FormatType.ShortDateShortTime;
            dtSelected.Location = new Point(205, 4);
            dtSelected.Name = "dtSelected";
            dtSelected.Size = new Size(115, 23);
            dtSelected.TabIndex = 2;
            //dtSelected.Value = new DateTime(0L);
            // 
            // dtAuditInfo
            // 
            dtAuditInfo.ButtonsSettings.UpDownButton.Visible = false;
            dtAuditInfo.FormatType = C1.Win.Input.FormatType.ShortDateShortTime;
            dtAuditInfo.Location = new Point(339, 4);
            dtAuditInfo.Name = "dtAuditInfo";
            dtAuditInfo.ReadOnly = true;
            dtAuditInfo.Size = new Size(115, 23);
            dtAuditInfo.TabIndex = 2;
            //dtAuditInfo.Value = new DateTime(0L);
            // 
            // StatusControl
            // 
            AutoScaleDimensions = new SizeF(7F, 15F);
            AutoScaleMode = AutoScaleMode.Font;
            AutoSize = true;
            Controls.Add(dtAuditInfo);
            Controls.Add(dtSelected);
            Controls.Add(chkSelected);
            Controls.Add(lNameStatus);
            Name = "StatusControl";
            Size = new Size(465, 31);
            ((System.ComponentModel.ISupportInitialize)lNameStatus).EndInit();
            ((System.ComponentModel.ISupportInitialize)chkSelected).EndInit();
            ((System.ComponentModel.ISupportInitialize)dtSelected).EndInit();
            ((System.ComponentModel.ISupportInitialize)dtAuditInfo).EndInit();
            ResumeLayout(false);
            PerformLayout();
        }

        #endregion

        private C1.Win.Input.C1Label lNameStatus;
        private C1.Win.Input.C1CheckBox chkSelected;
        private C1.Win.Calendar.C1DateEdit dtSelected;
        private C1.Win.Calendar.C1DateEdit dtAuditInfo;
    }
}
