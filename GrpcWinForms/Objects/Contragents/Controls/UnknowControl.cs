using GrpcCommonNet.Library.Common;
using System.ComponentModel;

namespace GrpcWinForms.Objects.Contragents.Forms
{
    /// <summary>Данные неизвестного контрагента (не юрлицо и не физлицо): только краткое наименование.</summary>
    public partial class UnknowControl : UserControl
    {
        public UnknowControl()
        {
            InitializeComponent();
            if (LicenseManager.UsageMode == LicenseUsageMode.Designtime) return;

            textBoxName.MaxLength = 30;          // длина поля в БД
        }

        /// <summary>Только просмотр.</summary>
        [Browsable(false), DesignerSerializationVisibility(DesignerSerializationVisibility.Hidden)]
        public bool ReadOnly
        {
            set => textBoxName.ReadOnly = value;
        }

        public void ShowContragent(Contragent contragent)
        {
            textBoxId.Text = contragent.Id > 0 ? contragent.Id.ToString() : string.Empty;
            textBoxName.Text = contragent.Name;
        }

        /// <summary>Записывает введённое в контрагента.</summary>
        public void Fill(Contragent contragent) => contragent.Name = textBoxName.Text.Trim();
    }
}
