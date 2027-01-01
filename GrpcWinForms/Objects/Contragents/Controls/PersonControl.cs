using GrpcCommonNet.Library.Common;
using GrpcWinForms.Objects.Contragents.Models;
using System.Collections;
using System.ComponentModel;

namespace GrpcWinForms.Objects.Contragents.Forms
{
    /// <summary>
    /// Данные физлица: показ (ReadOnly) и ввод. Полное и краткое имя составляются из фамилии, имени и
    /// отчества, пока их не изменили вручную.
    /// </summary>
    public partial class PersonControl : UserControl
    {
        private bool showing;                       // поля заполняются из кода
        private string autoFull = string.Empty;     // составленные имена: пока в поле они, поле обновляется само
        private string autoShort = string.Empty;

        public PersonControl()
        {
            InitializeComponent();
            if (LicenseManager.UsageMode == LicenseUsageMode.Designtime) return;

            CountryBox.Setup(cbCountry);
            comboBoxSex.Items.AddRange(new object[] { "", "Мужской", "Женский" });
            // Длины полей в БД
            textBoxSurName.MaxLength = textBoxFirstName.MaxLength = textBoxPatronymic.MaxLength = 50;
            textBoxName.MaxLength = textBoxNameLat.MaxLength = 100;
            textBoxNameShort.MaxLength = 30;
            textBoxPrefix.MaxLength = textBoxPassportSeries.MaxLength = 5;
            textBoxTaxno.MaxLength = textBoxInps.MaxLength = 14;
            textBoxPassportNumber.MaxLength = 20;
            foreach (TextBox box in new[] { textBoxIssuedBy, textBoxAddress, textBoxAddressResidence, textBoxPhone, textBoxEmail, textBoxComment })
                box.MaxLength = 255;

            textBoxSurName.TextChanged += (s, e) => ComposeNames();
            textBoxFirstName.TextChanged += (s, e) => ComposeNames();
            textBoxPatronymic.TextChanged += (s, e) => ComposeNames();
        }

        /// <summary>Только просмотр.</summary>
        [Browsable(false), DesignerSerializationVisibility(DesignerSerializationVisibility.Hidden)]
        public bool ReadOnly
        {
            set
            {
                foreach (TextBox box in groupBoxMain.Controls.OfType<TextBox>()
                             .Concat(tableLayoutPanel1.Controls.OfType<TextBox>())
                             .Concat(groupBoxPassport.Controls.OfType<TextBox>())
                             .Concat(groupBoxOther.Controls.OfType<TextBox>()))
                    box.ReadOnly = value || box == textBoxId;
                cbCountry.ReadOnly = value;
                comboBoxSex.Enabled = !value;
                dateTimePickerPassportDate.Enabled = dateTimePickerExpiredDate.Enabled =
                    dateTimePickerBirthDate.Enabled = dateTimePickerDateActualized.Enabled = !value;
            }
        }

        /// <summary>Список стран для выбора.</summary>
        public void SetCountries(IList countries) => cbCountry.ItemsSource = countries;

        public void ShowContragent(Contragent contragent)
        {
            Person person = contragent.Person ?? new Person();
            showing = true;
            try
            {
                textBoxId.Text = contragent.Id > 0 ? contragent.Id.ToString() : string.Empty;
                textBoxSurName.Text = person.PersonSurname;
                textBoxFirstName.Text = person.PersonFirstName;
                textBoxPatronymic.Text = person.PersonPatronymic;
                textBoxName.Text = person.PersonName;
                textBoxNameLat.Text = person.PersonLatName;
                textBoxNameShort.Text = contragent.Name;
                textBoxPrefix.Text = contragent.Prefix;
                textBoxTaxno.Text = contragent.Taxno;
                textBoxInps.Text = person.PersonInps;
                textBoxPassportSeries.Text = person.PersonPassportSeries;
                textBoxPassportNumber.Text = person.PersonPassportNumber;
                SetDate(dateTimePickerPassportDate, ContragentFormFields.ToDate(person.PersonPassportDateIssue));
                SetDate(dateTimePickerExpiredDate, ContragentFormFields.ToDate(person.PersonPassportDateExpired));
                textBoxIssuedBy.Text = person.PersonPassportIssuedBy;
                textBoxAddress.Text = person.PersonAddressRegistration;
                textBoxAddressResidence.Text = person.PersonAddressResidence;
                textBoxPhone.Text = person.PersonPhone;
                textBoxEmail.Text = person.PersonEmail;
                cbCountry.SetSelected(contragent.CountryId, contragent.CountrySymbol);
                dateTimePickerDateActualized.Value = ContragentFormFields.ToDate(person.PersonDateActualized) ?? DateTime.Today;
                SetDate(dateTimePickerBirthDate, ContragentFormFields.ToDate(person.PersonBirthDate));
                comboBoxSex.SelectedIndex = person.HasPersonSex && person.PersonSex is 0 or 1 ? person.PersonSex + 1 : 0;
                textBoxComment.Text = person.PersonComment;
            }
            finally
            {
                showing = false;
            }
            (autoFull, autoShort) = Compose();
        }

        /// <summary>Записывает введённое в контрагента (поля, которых в форме нет, не меняются).</summary>
        public void Fill(Contragent contragent)
        {
            contragent.Name = textBoxNameShort.Text.Trim();
            contragent.Taxno = textBoxTaxno.Text.Trim();
            contragent.Prefix = textBoxPrefix.Text.Trim();
            contragent.CountryId = cbCountry.SelectedId;

            Person person = contragent.Person ??= new Person();
            person.PersonSurname = textBoxSurName.Text.Trim();
            person.PersonFirstName = textBoxFirstName.Text.Trim();
            person.PersonPatronymic = textBoxPatronymic.Text.Trim();
            person.PersonName = textBoxName.Text.Trim();
            person.PersonLatName = textBoxNameLat.Text.Trim();
            person.PersonInps = textBoxInps.Text.Trim();
            person.PersonPassportSeries = textBoxPassportSeries.Text.Trim();
            person.PersonPassportNumber = textBoxPassportNumber.Text.Trim();
            person.PersonPassportDateIssue = ContragentFormFields.ToTimestamp(GetDate(dateTimePickerPassportDate));
            person.PersonPassportDateExpired = ContragentFormFields.ToTimestamp(GetDate(dateTimePickerExpiredDate));
            person.PersonPassportIssuedBy = textBoxIssuedBy.Text.Trim();
            person.PersonAddressRegistration = textBoxAddress.Text.Trim();
            person.PersonAddressResidence = textBoxAddressResidence.Text.Trim();
            person.PersonPhone = textBoxPhone.Text.Trim();
            person.PersonEmail = textBoxEmail.Text.Trim();
            person.PersonDateActualized = ContragentFormFields.ToTimestamp(dateTimePickerDateActualized.Value);
            person.PersonBirthDate = ContragentFormFields.ToTimestamp(GetDate(dateTimePickerBirthDate));
            if (comboBoxSex.SelectedIndex > 0) person.PersonSex = comboBoxSex.SelectedIndex - 1;
            else person.ClearPersonSex();
            person.PersonComment = textBoxComment.Text.Trim();
        }

        #region Имена и даты

        private void ComposeNames()
        {
            if (showing) return;
            (string full, string shortName) = Compose();
            if (textBoxName.Text.Trim().Length == 0 || textBoxName.Text.Trim() == autoFull) textBoxName.Text = full;
            if (textBoxNameShort.Text.Trim().Length == 0 || textBoxNameShort.Text.Trim() == autoShort) textBoxNameShort.Text = shortName;
            (autoFull, autoShort) = (full, shortName);
        }

        /// <summary>«Иванов Иван Петрович» и «Иванов И.П.».</summary>
        private (string Full, string Short) Compose()
        {
            string surname = textBoxSurName.Text.Trim();
            string first = textBoxFirstName.Text.Trim();
            string patronymic = textBoxPatronymic.Text.Trim();
            string full = string.Join(" ", new[] { surname, first, patronymic }.Where(s => s.Length > 0));
            string initials = (first.Length > 0 ? first[..1] + "." : "") + (first.Length > 0 && patronymic.Length > 0 ? patronymic[..1] + "." : "");
            return (Cut(full, 100), Cut((surname + " " + initials).Trim(), 30));
        }

        private static string Cut(string text, int length) => text.Length <= length ? text : text[..length].Trim();

        /// <summary>Дата с флажком: флажок снят — не указана.</summary>
        private static void SetDate(DateTimePicker picker, DateTime? value)
        {
            picker.Value = value ?? DateTime.Today;
            picker.Checked = value != null;
        }

        private static DateTime? GetDate(DateTimePicker picker) => picker.Checked ? picker.Value.Date : null;

        #endregion

        private void label1_Click(object sender, EventArgs e)
        {

        }
    }
}
