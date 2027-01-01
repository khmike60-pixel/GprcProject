using GrpcCommonNet.Library.Common;
using GrpcWinForms.Models;
using GrpcWinForms.Objects.Contragents.Models;
using GrpcWinForms.Objects.Contragents.Repositories;

namespace GrpcWinForms.Objects.Contragents.Forms
{
    /// <summary>
    /// Создание и изменение контрагента — юрлица или физлица (модальная форма). На сервер отправляются
    /// только изменённые поля. Неизвестного контрагента можно только изменить — краткое наименование. Другая дата «Данные действуют с» — новая запись истории.
    /// </summary>
    public partial class ContragentForm : Form
    {
        private readonly int id;                // 0 — новый
        private Contragent source;              // данные до правки
        private bool saving;

        /// <summary>Сохранённый контрагент (после OK).</summary>
        public Contragent? SavedContragent { get; private set; }

        public ContragentForm() : this(0, NewContragent(ContragentType.Entity), "Новое юрлицо")
        {
        }

        private ContragentForm(int id, Contragent source, string title)
        {
            InitializeComponent();
            this.id = id;
            this.source = source;
            Text = title;
            entityControl.Visible = source.Type == ContragentType.Entity;
            personControl.Visible = source.Type == ContragentType.Person;
            unknowControl.Visible = source.Type == ContragentType.Unknown;
            entityControl.ReadOnly = personControl.ReadOnly = unknowControl.ReadOnly = false;
            if (source.Type == ContragentType.Unknown)
            {
                MinimumSize = new Size(570, 190);           // одно поле — низкая форма
                ClientSize = new Size(ClientSize.Width, 150);
            }

            btnOk.Enabled = false;               // до загрузки
            btnOk.Click += async (s, e) => await SaveAsync();
            Load += async (s, e) => await LoadFormAsync();
        }

        /// <summary>Новый контрагент.</summary>
        public static ContragentForm ForNew(ContragentType type) =>
            new(0, NewContragent(type), type == ContragentType.Person ? "Новое физлицо" : "Новое юрлицо");

        /// <summary>Изменение.</summary>
        public static ContragentForm ForEdit(Contragent contragent) =>
            new(contragent.Id, contragent, contragent.Type switch
            {
                ContragentType.Entity => "Юрлицо: ",
                ContragentType.Person => "Физлицо: ",
                _ => "Контрагент: "
            } + contragent.Name);

        /// <summary>Копия (contragent — со всеми данными): номера, которые не должны повторяться, не копируются.</summary>
        public static ContragentForm ForCopy(Contragent contragent)
        {
            Contragent copy = contragent.Clone();
            copy.Id = 0;
            copy.Taxno = string.Empty;
            if (copy.Entity != null)
            {
                copy.Entity.EntityId = 0;
                copy.Entity.EntityVatNumber = string.Empty;
                copy.Entity.EntityDateActualized = null;
            }
            if (copy.Person != null)
            {
                copy.Person.PersonId = 0;
                copy.Person.PersonDateActualized = null;
                copy.Person.PersonInps = copy.Person.PersonPassportSeries = copy.Person.PersonPassportNumber = string.Empty;
                copy.Person.PersonPassportDateIssue = copy.Person.PersonPassportDateExpired = null;
                copy.Person.PersonPassportIssuedBy = string.Empty;
            }
            return new(0, copy, copy.Type == ContragentType.Person ? "Новое физлицо (копия)" : "Новое юрлицо (копия)");
        }

        private static Contragent NewContragent(ContragentType type)
        {
            var contragent = new Contragent { Type = type };
            if (type == ContragentType.Person) contragent.Person = new Person();
            else contragent.Entity = new Entity();
            return contragent;
        }

        private async Task LoadFormAsync()
        {
            IDisposable busy = Utils.Busy(this);
            try
            {
                List<Location> countries = source.Type == ContragentType.Unknown ? new List<Location>()
                    : await ContragentsRepository.ListCountriesAsync();
                if (id > 0) source = await ContragentsRepository.GetAsync(id);
                if (IsDisposed) return;

                if (source.Type == ContragentType.Person)
                {
                    personControl.SetCountries(countries);
                    personControl.ShowContragent(source);
                }
                else if (source.Type == ContragentType.Unknown) unknowControl.ShowContragent(source);
                else
                {
                    entityControl.SetCountries(countries);
                    entityControl.ShowContragent(source);
                }
                btnOk.Enabled = true;
            }
            catch (Exception ex)
            {
                busy.Dispose();
                if (IsDisposed) return;
                MessageBox.Show(this, "Ошибка при загрузке контрагента: " + ex.Message, Text, MessageBoxButtons.OK, MessageBoxIcon.Error);
                DialogResult = DialogResult.Cancel;
                Close();
            }
            finally
            {
                busy.Dispose();
            }
        }

        private async Task SaveAsync()
        {
            if (saving) return;

            bool isPerson = source.Type == ContragentType.Person;
            Contragent edited = source.Clone();
            if (isPerson) personControl.Fill(edited);
            else if (source.Type == ContragentType.Unknown) unknowControl.Fill(edited);
            else entityControl.Fill(edited);

            // У старых записей обязательные поля бывают пустыми: их проверяет сервер, и только если поле меняют
            string? error = id > 0 ? null :
                isPerson
                    ? edited.Person.PersonSurname.Length == 0 ? "Укажите фамилию."
                        : edited.Person.PersonFirstName.Length == 0 ? "Укажите имя." : null
                    : edited.Name.Length == 0 ? "Укажите краткое наименование."
                        : edited.CountryId == 0 ? "Выберите страну регистрации." : null;
            if (error != null)
            {
                MessageBox.Show(this, error, Text, MessageBoxButtons.OK, MessageBoxIcon.Information);
                return;
            }

            List<string> changed = ContragentFormFields.Changed(source, edited);
            if (id > 0)
            {
                if (changed.Count == 0)
                {
                    DialogResult = DialogResult.Cancel;
                    Close();
                    return;
                }
                if (!ConfirmNewRecord(edited, changed)) return;
            }

            saving = true;
            btnOk.Enabled = false;
            IDisposable busy = Utils.Busy(this);
            try
            {
                SavedContragent = id > 0
                    ? await ContragentsRepository.UpdateAsync(edited, changed)
                    : await ContragentsRepository.CreateAsync(edited);
            }
            catch (Exception ex)
            {
                busy.Dispose();
                if (!IsDisposed)
                    MessageBox.Show(this, ex.Message, "Контрагент не сохранён", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return;
            }
            finally
            {
                saving = false;
                busy.Dispose();
                if (!IsDisposed) btnOk.Enabled = true;
            }

            DialogResult = DialogResult.OK;
            Close();
        }

        /// <summary>Изменена «Данные действуют с»: прежние данные останутся в истории — предупредить.</summary>
        private bool ConfirmNewRecord(Contragent edited, List<string> changed)
        {
            bool isPerson = source.Type == ContragentType.Person;
            if (!changed.Contains(isPerson ? ContragentFormFields.PersonDate : ContragentFormFields.EntityDate)) return true;

            DateTime? before = ContragentFormFields.ToDate(isPerson ? source.Person?.PersonDateActualized : source.Entity?.EntityDateActualized);
            if (before == null) return true;     // записи данных ещё не было
            DateTime? after = ContragentFormFields.ToDate(isPerson ? edited.Person.PersonDateActualized : edited.Entity.EntityDateActualized);

            return MessageBox.Show(this,
                $"Данные будут записаны как действующие с {after:dd.MM.yyyy}. Прежние, с {before:dd.MM.yyyy}, останутся в истории.\nСохранить?",
                Text, MessageBoxButtons.YesNo, MessageBoxIcon.Question) == DialogResult.Yes;
        }
    }
}
