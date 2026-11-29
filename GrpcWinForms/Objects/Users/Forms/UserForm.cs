using GrpcCommonNet.Library.Common;
using GrpcWinForms.Controls.CompanyDropDown;
using GrpcWinForms.Objects.Contragents.Forms;
using GrpcWinForms.Objects.Users.Presenters;
using GrpcWinForms.Objects.Users.Views;
using System.ComponentModel;

namespace GrpcWinForms.Objects.Users.Forms
{
    public partial class UserForm : Form, IUserView
    {
        private readonly UserPresenter presenter;
        private Contragent? selectedContragent;
        private Func<string, Task<IReadOnlyList<Contragent>>>? contragentSearch;

        public User User { get; set; } = new User();

        /// <summary>true — создаётся новый пользователь.</summary>
        public bool IsNew { get; set; }

        public UserForm()
        {
            InitializeComponent();
            presenter = new UserPresenter(this);
            companyDropDown.ModalButtonClick += lookupContragent_ModalButtonClick;
        }

        // IUserView — свойства отображения
        string IUserView.UserSymbol => textBoxSymbol.Text;
        string IUserView.UserLogin => textBoxLogin.Text;
        string IUserView.UserPassword => textBoxPassword.Text;
        string IUserView.UserName => textBoxShortName.Text;
        bool IUserView.UserIsBlocked => checkBoxIsBlocked.Checked;

        Func<string, Task<IReadOnlyList<Contragent>>>? IUserView.ContragentSearch
        {
            get => contragentSearch;
            set
            {
                contragentSearch = value;
                // Асинхронный источник — список грузится без блокировки интерфейса.
                companyDropDown.GetDataSourceFuncAsync = value == null ? null : LoadCompaniesAsync;
            }
        }

        Contragent? IUserView.SelectedContragent
        {
            // Контрагент, выбранный прямо в выпадающем списке, попадает в CompanyDropDown.SelectedItem;
            // выбранный через кнопку выбора или загруженный из модели — в selectedContragent.
            get => companyDropDown.SelectedItem.Id != 0 ? companyDropDown.SelectedCompany : selectedContragent;
            set
            {
                selectedContragent = value;
                if (value != null)
                    companyDropDown.SelectedCompany = value;
                else
                    companyDropDown.Text = string.Empty;
            }
        }

        // События интерфейса
        public event EventHandler? OkClicked;
        public event EventHandler? CancelClicked;
        public event EventHandler? ContragentSelectRequested;

        void IUserView.CloseWithResult(DialogResult result) { DialogResult = result; Close(); }

        void IUserView.ShowMessage(string text, string caption) => MessageBox.Show(text, caption);

        Contragent? IUserView.ChooseContragent()
        {
            using var form = new ContragentsShortForm { DialogMode = true };
            return form.ShowDialog(this) == DialogResult.OK ? form.SelectedItem : null;
        }

        private void UserForm_Load(object sender, EventArgs e)
        {
            // Инициализация полей формы из модели
            Text = IsNew ? "Новый пользователь" : "Пользователь";

            ((IUserView)this).SelectedContragent = User.Contragent;
            textBoxSymbol.Text = User.UserSymbol;
            textBoxLogin.Text = User.UserLogin;
            textBoxPassword.Text = User.UserPassword;
            textBoxPassword.PlaceholderText = IsNew ? "Обязательно" : "Пусто — не менять";
            textBoxShortName.Text = User.UserName;
            checkBoxIsBlocked.Checked = User.UserIsBlocked;
        }

        private void lookupContragent_ModalButtonClick(object? sender, EventArgs e)
        {
            ContragentSelectRequested?.Invoke(this, EventArgs.Empty);
        }

        // Эти методы обязаны существовать — Designer ссылается на них
        private async void buttonOk_Click(object sender, EventArgs e)
        {
            bool hadContragentText = !string.IsNullOrEmpty(companyDropDown.Text);

            // Поле контрагента проверяет введённый текст асинхронно при потере фокуса —
            // дожидаемся результата, чтобы не прочитать устаревший выбор.
            buttonOk.Enabled = false;
            try
            {
                await companyDropDown.WhenIdleAsync();
            }
            finally
            {
                if (!IsDisposed)
                    buttonOk.Enabled = true;
            }

            if (IsDisposed)
                return;

            // Контрагент не найден, поле очищено и показано сообщение — форму не закрываем.
            if (hadContragentText && string.IsNullOrEmpty(companyDropDown.Text))
                return;

            OkClicked?.Invoke(this, EventArgs.Empty);
        }

        private void buttonCancel_Click(object sender, EventArgs e)
        {
            CancelClicked?.Invoke(this, EventArgs.Empty);
        }

        private async Task<BindingList<Company>> LoadCompaniesAsync(string filter)
        {
            BindingList<Company> companies = new BindingList<Company>();

            var search = contragentSearch;
            if (search == null)
                return companies;

            foreach (Contragent item in await search(filter))
            {
                companies.Add(new Company()
                {
                    Id = item.Id,
                    Name = item.Name,
                    TaxNo = item.Taxno
                });
            }
            return companies;
        }
    }
}
