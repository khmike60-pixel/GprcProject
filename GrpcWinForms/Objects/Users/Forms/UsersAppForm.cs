using GrpcCommonNet.Library.Common;
using GrpcWinForms.Controls;
using GrpcWinForms.Models;
using GrpcWinForms.Objects.Applications;
using GrpcWinForms.Objects.Users.Presenters;
using GrpcWinForms.Objects.Users.Views;
using System.ComponentModel;
using Application = GrpcCommonNet.Library.Common.Application;

namespace GrpcWinForms.Objects.Users.Forms
{
    public partial class UsersAppForm : Form, IUsersAppView
    {
        private readonly UsersAppPresenter presenter;
        private BindingList<User> users = new();
        private BindingList<ApplicationUser> applications = new();

        // Индикаторы загрузки
        private readonly Loader loaderUsers = new Loader();
        private readonly Loader loaderApps = new Loader();

        // События для презентера
        public event EventHandler? ViewLoaded;
        public event EventHandler? UsersSelectionChanged;
        public event EventHandler? RefreshUsersRequested;
        public event EventHandler? RefreshAppsRequested;

        public event EventHandler? CreateUserRequested;
        public event EventHandler? EditUserRequested;
        public event EventHandler? DeleteUserRequested;

        public event EventHandler? AppNewRequested;
        public event EventHandler? AppDeleteRequested;

        public UsersAppForm()
        {
            InitializeComponent();
            presenter = new UsersAppPresenter(this);

            loaderUsers.Parent = smartGridUsers1;
            loaderApps.Parent = smartGridApps1;
            loaderApps.Location = new System.Drawing.Point(0, 0);
            loaderUsers.Size = smartGridUsers1.Size;
            loaderApps.Size = smartGridApps1.Size;

            // Поиск по Enter в полях фильтра
            textAbbrev.KeyDown += FilterTextBox_KeyDown;
            textBoxApp.KeyDown += FilterTextBox_KeyDown;
        }

        #region IUsersAppView: данные

        BindingList<User> IUsersAppView.Users
        {
            set
            {
                smartGridUsers1.SelectedRows?.Clear();
                users = value;
                smartGridUsers1.DataSource = users;
            }
        }

        BindingList<ApplicationUser> IUsersAppView.Applications
        {
            set
            {
                smartGridApps1.SelectedRows?.Clear();
                applications = value;
                smartGridApps1.DataSource = applications;
            }
        }

        string IUsersAppView.LoginFilter => textAbbrev.Text;

        string IUsersAppView.ApplicationFilter => textBoxApp.Text;

        bool? IUsersAppView.IsBlockedFilter => c1ComboBoxIsBlocked.Text switch
        {
            "Активные" => false,
            "Блокированы" => true,
            _ => null
        };

        #endregion

        #region IUsersAppView: выбор

        User? IUsersAppView.CurrentSelectedUser => GetCurrentItem<User>(smartGridUsers1);

        ApplicationUser? IUsersAppView.CurrentSelectedApplicationUser => GetCurrentItem<ApplicationUser>(smartGridApps1);

        IList<User> IUsersAppView.CheckedUsers => GetCheckedItems<User>(smartGridUsers1);

        IList<ApplicationUser> IUsersAppView.CheckedApplicationUsers => GetCheckedItems<ApplicationUser>(smartGridApps1);

        void IUsersAppView.InsertUserBeforeCurrent(User user) => smartGridUsers1.InsertBeforeCurrent(users, user);

        void IUsersAppView.ReplaceUser(User oldUser, User newUser) => smartGridUsers1.ReplaceItem(users, oldUser, newUser);

        void IUsersAppView.RemoveUsers(IEnumerable<User> removed) => smartGridUsers1.RemoveItems(users, removed);

        void IUsersAppView.RemoveApplicationUsers(IEnumerable<ApplicationUser> removed) =>
            smartGridApps1.RemoveItems(applications, removed);

        private static T? GetCurrentItem<T>(SmartLib.SmartGrid grid) where T : class
        {
            int row = grid.Row;
            if (row < grid.Rows.Fixed || row >= grid.Rows.Count) return null;
            return grid.Rows[row].DataSource as T;
        }

        /// <summary>Элементы, строки которых отмечены в первой колонке грида.</summary>
        private static List<T> GetCheckedItems<T>(SmartLib.SmartGrid grid) where T : class
        {
            var result = new List<T>();
            if (grid.SelectedRows == null) return result;

            foreach (int row in grid.SelectedRows)
            {
                if (row < grid.Rows.Fixed || row >= grid.Rows.Count) continue;
                if (grid.Rows[row].DataSource is T item)
                    result.Add(item);
            }
            return result;
        }

        #endregion

        #region IUsersAppView: диалоги и сообщения

        User? IUserDialogs.EditUser(User user, bool isNew)
        {
            // Редактируем копию, чтобы отмена не меняла данные в гриде
            using var form = new UserForm { IsNew = isNew, User = user.Clone() };
            return form.ShowDialog(this) == DialogResult.OK ? form.User : null;
        }

        IList<Application> IUsersAppView.ChooseApplications()
        {
            using var form = new ApplicationsForm { IsChoiceMode = true };
            if (form.ShowDialog(this) != DialogResult.OK)
                return new List<Application>();

            List<Application>? marked = form.SelectedApps;
            if (marked != null && marked.Count > 0)
                return marked;

            Application? current = form.SelectedApplication;
            return current == null ? new List<Application>() : new List<Application> { current };
        }

        void IUserDialogs.ShowMessage(string text, string caption) => MessageBox.Show(text, caption);

        bool IUserDialogs.Confirm(string text, string caption) =>
            MessageBox.Show(text, caption, MessageBoxButtons.YesNo, MessageBoxIcon.Question) == DialogResult.Yes;

        void IUsersAppView.ShowUsersLoader() => loaderUsers.ShowLoader();
        void IUsersAppView.HideUsersLoader() => loaderUsers.HideLoader();
        void IUsersAppView.ShowAppsLoader() => loaderApps.ShowLoader();
        void IUsersAppView.HideAppsLoader() => loaderApps.HideLoader();

        #endregion

        #region Обработчики событий формы

        private void UsersAppForm_Load(object sender, EventArgs e)
        {
            ViewLoaded?.Invoke(this, EventArgs.Empty);

            c1ComboBoxIsBlocked.SelectedText = "Все";
            // Подписываемся после начальной установки, чтобы не запускать лишнее обновление
            c1ComboBoxIsBlocked.TextChanged += c1ComboBoxIsBlocked_TextChanged;
        }

        private void FilterTextBox_KeyDown(object? sender, KeyEventArgs e)
        {
            if (e.KeyCode != Keys.Enter) return;

            e.SuppressKeyPress = true;
            RefreshUsersRequested?.Invoke(this, EventArgs.Empty);
        }

        private void c1ComboBoxIsBlocked_TextChanged(object? sender, EventArgs e)
        {
            // Обновляем только когда выбран один из пунктов списка, а не при вводе произвольного текста
            if (c1ComboBoxIsBlocked.Text is "Все" or "Активные" or "Блокированы")
                RefreshUsersRequested?.Invoke(this, EventArgs.Empty);
        }

        private void smartGridUsers_AfterSelChange(object sender, C1.Win.FlexGrid.RangeEventArgs e)
        {
            UsersSelectionChanged?.Invoke(this, EventArgs.Empty);
        }

        private void toolStripButtonUserRefresh_Click(object sender, EventArgs e)
        {
            RefreshUsersRequested?.Invoke(this, EventArgs.Empty);
        }

        private void toolStripButtonUserNew_Click(object sender, EventArgs e)
        {
            CreateUserRequested?.Invoke(this, EventArgs.Empty);
        }

        private void toolStripButtonUserEdit_Click(object sender, EventArgs e)
        {
            EditUserRequested?.Invoke(this, EventArgs.Empty);
        }

        private void toolStripButtonUserDelete_Click(object sender, EventArgs e)
        {
            DeleteUserRequested?.Invoke(this, EventArgs.Empty);
        }

        private void toolStripButtonAppRefresh_Click(object sender, EventArgs e)
        {
            RefreshAppsRequested?.Invoke(this, EventArgs.Empty);
        }

        private void toolStripButtonAppNew_Click(object sender, EventArgs e)
        {
            AppNewRequested?.Invoke(this, EventArgs.Empty);
        }

        private void toolStripButtonAppDelete_Click(object sender, EventArgs e)
        {
            AppDeleteRequested?.Invoke(this, EventArgs.Empty);
        }

        // Unbound value handlers — view-логика
        private void smartGridUsers_GetUnboundValue(object sender, C1.Win.FlexGrid.UnboundValueEventArgs e)
        {
            if (smartGridUsers1.Rows[e.Row].DataSource is not User user) return;

            switch (smartGridUsers1.Cols[e.Col].Name)
            {
                case "colContragentName":
                    if (user.Contragent == null || user.Contragent.Id == 0)
                        e.Value = user.UserName;
                    else
                        e.Value = user.Contragent.Name;
                    break;
                case "colUserIsBlocked":
                    e.Value = user.UserIsBlocked ? true : string.Empty;
                    break;
                case "colShortName":
                    e.Value = user.UserName;
                    break;
            }
        }

        private void smartGridApps_GetUnboundValue(object sender, C1.Win.FlexGrid.UnboundValueEventArgs e)
        {
            if (smartGridApps1.Rows[e.Row].DataSource is not ApplicationUser relApp) return;

            Application? app = relApp.Application;
            if (app == null) return;

            switch (smartGridApps1.Cols[e.Col].Name)
            {
                case "colAppId":
                    e.Value = app.Id;
                    break;
                case "colAppName":
                    e.Value = app.Name;
                    break;
                case "colAppDb":
                    e.Value = app.Db;
                    break;
                case "colAppProduct":
                    e.Value = app.Product;
                    break;
            }
        }

        #endregion
    }
}
