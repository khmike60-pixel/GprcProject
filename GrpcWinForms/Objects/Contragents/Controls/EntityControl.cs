using GrpcCommonNet.Library.Common;
using GrpcWinForms.Objects.Contragents.Models;
using System.Collections;
using System.ComponentModel;

namespace GrpcWinForms.Objects.Contragents.Forms
{
    /// <summary>Данные юрлица: показ (ReadOnly) и ввод.</summary>
    public partial class EntityControl : UserControl
    {
        public EntityControl()
        {
            InitializeComponent();
            if (LicenseManager.UsageMode == LicenseUsageMode.Designtime) return;

            CountryBox.Setup(cbCountry);
            // Длины полей в БД
            textBoxName.MaxLength = 30;
            textBoxTaxno.MaxLength = 20;
            textBoxVatCode.MaxLength = 12;
            textBoxPrefix.MaxLength = 5;
            textBoxContactorPosition.MaxLength = 60;
            textBoxComment.MaxLength = 2000;
            foreach (TextBox box in new[] { textBoxNameFull, textBoxNameLat, textBoxAddress, textBoxAddressLat, textBoxAddressFact,
                         textBoxEntityPhone, textBoxEmail, textBoxSite, textBoxContactor, textBoxContactorPhone })
                box.MaxLength = 100;
        }

        /// <summary>Только просмотр.</summary>
        [Browsable(false), DesignerSerializationVisibility(DesignerSerializationVisibility.Hidden)]
        public bool ReadOnly
        {
            set
            {
                foreach (TextBox box in groupBoxMain.Controls.OfType<TextBox>()
                             .Concat(groupBoxAddresses.Controls.OfType<TextBox>()).Append(textBoxComment))
                    box.ReadOnly = value || box == textBoxId;
                cbCountry.ReadOnly = value;
                dateTimePickerDateActualized.Enabled = !value;
            }
        }

        /// <summary>Список стран для выбора.</summary>
        public void SetCountries(IList countries) => cbCountry.ItemsSource = countries;

        public void ShowContragent(Contragent contragent)
        {
            Entity entity = contragent.Entity ?? new Entity();
            textBoxId.Text = contragent.Id > 0 ? contragent.Id.ToString() : string.Empty;
            textBoxName.Text = contragent.Name;
            textBoxTaxno.Text = contragent.Taxno;
            textBoxPrefix.Text = contragent.Prefix;
            cbCountry.SetSelected(contragent.CountryId, contragent.CountrySymbol);
            textBoxVatCode.Text = entity.EntityVatNumber;
            textBoxNameFull.Text = entity.EntityName;
            textBoxNameLat.Text = entity.EntityLatName;
            dateTimePickerDateActualized.Value = ContragentFormFields.ToDate(entity.EntityDateActualized) ?? DateTime.Today;
            textBoxAddress.Text = entity.EntityAddress;
            textBoxAddressLat.Text = entity.EntityLatAddress;
            textBoxAddressFact.Text = entity.EntityFactAddress;
            textBoxEntityPhone.Text = entity.EntityPhone;
            textBoxEmail.Text = entity.EntityEmail;
            textBoxSite.Text = entity.EnitySite;
            textBoxContactor.Text = entity.EntityContactor;
            textBoxContactorPosition.Text = entity.EntityContactorPosition;
            textBoxContactorPhone.Text = entity.EntityContactorPhone;
            textBoxComment.Text = entity.EnityComment;
        }

        /// <summary>Записывает введённое в контрагента (поля, которых в форме нет, не меняются).</summary>
        public void Fill(Contragent contragent)
        {
            contragent.Name = textBoxName.Text.Trim();
            contragent.Taxno = textBoxTaxno.Text.Trim();
            contragent.Prefix = textBoxPrefix.Text.Trim();
            contragent.CountryId = cbCountry.SelectedId;

            Entity entity = contragent.Entity ??= new Entity();
            entity.EntityVatNumber = textBoxVatCode.Text.Trim();
            entity.EntityName = textBoxNameFull.Text.Trim();
            entity.EntityLatName = textBoxNameLat.Text.Trim();
            entity.EntityDateActualized = ContragentFormFields.ToTimestamp(dateTimePickerDateActualized.Value);
            entity.EntityAddress = textBoxAddress.Text.Trim();
            entity.EntityLatAddress = textBoxAddressLat.Text.Trim();
            entity.EntityFactAddress = textBoxAddressFact.Text.Trim();
            entity.EntityPhone = textBoxEntityPhone.Text.Trim();
            entity.EntityEmail = textBoxEmail.Text.Trim();
            entity.EnitySite = textBoxSite.Text.Trim();
            entity.EntityContactor = textBoxContactor.Text.Trim();
            entity.EntityContactorPosition = textBoxContactorPosition.Text.Trim();
            entity.EntityContactorPhone = textBoxContactorPhone.Text.Trim();
            entity.EnityComment = textBoxComment.Text.Trim();
        }

        private void labelPrefix_Click(object sender, EventArgs e)
        {

        }
    }
}
