using GrpcCommonNet.Library.Common;
using GrpcWinForms.Controls;
using GrpcWinForms.Objects.Users.Presenters;
using GrpcWinForms.Objects.Users.Views;
using System.ComponentModel;

namespace GrpcWinForms.Objects.Users.Forms
{
    public partial class UsersForm : Form, IUsersView
    {
        private readonly UsersPresenter presenter;
        private BindingList<User> users = new BindingList<User>();
        private User? selectedItem;

        public bool DialogMode { get; set; } = false;
        public User SelectedItem { get => selectedItem!; set => selectedItem = value; }

        public event EventHandler? ViewLoaded;
        public event EventHandler? RefreshRequested;
        public event EventHandler? ItemDoubleClicked;
        public event EventHandler? CreateRequested;
        public event EventHandler? EditRequested;
        public event EventHandler? DeleteRequested;

        public UsersForm()
        {
            InitializeComponent();
            presenter = new UsersPresenter(this);
        }

        #region IUsersView

        BindingList<User> IUsersView.Users
        {
            set
            {
                smartGrid.SelectedRows?.Clear();
                users = value;
                smartGrid.DataSource = users;
            }
        }

        User? IUsersView.CurrentSelectedUser
        {
            get
            {
                int row = smartGrid.Row;
                if (row < smartGrid.Rows.Fixed || row >= smartGrid.Rows.Count) return null;
                return smartGrid.Rows[row].DataSource as User;
            }
        }

        IList<User> IUsersView.CheckedUsers
        {
            get
            {
                var result = new List<User>();
                if (smartGrid.SelectedRows == null) return result;

                foreach (int row in smartGrid.SelectedRows)
                {
                    if (row < smartGrid.Rows.Fixed || row >= smartGrid.Rows.Count) continue;
                    if (smartGrid.Rows[row].DataSource is User user)
                        result.Add(user);
                }
                return result;
            }
        }

        void IUsersView.InsertUserBeforeCurrent(User user) => smartGrid.InsertBeforeCurrent(users, user);

        void IUsersView.ReplaceUser(User oldUser, User newUser) => smartGrid.ReplaceItem(users, oldUser, newUser);

        void IUsersView.RemoveUsers(IEnumerable<User> removed) => smartGrid.RemoveItems(users, removed);

        void IUsersView.CloseWithResult(DialogResult result) { DialogResult = result; Close(); }

        #endregion

        #region IUserDialogs

        public User? EditUser(User user, bool isNew)
        {
            // Редактируем копию, чтобы отмена не меняла данные в гриде
            using var form = new UserForm { IsNew = isNew, User = user.Clone() };
            return form.ShowDialog(this) == DialogResult.OK ? form.User : null;
        }

        public void ShowMessage(string text, string caption = "") => MessageBox.Show(text, caption);

        public bool Confirm(string text, string caption = "") =>
            MessageBox.Show(text, caption, MessageBoxButtons.YesNo, MessageBoxIcon.Question) == DialogResult.Yes;

        #endregion

        #region Обработчики событий формы

        private void UsersForm_Load(object sender, EventArgs e)
        {
            ViewLoaded?.Invoke(this, EventArgs.Empty);
        }

        private void toolStripButtonRefresh_Click(object sender, EventArgs e)
        {
            RefreshRequested?.Invoke(this, EventArgs.Empty);
        }

        private void toolStripButtonNew_Click(object sender, EventArgs e)
        {
            CreateRequested?.Invoke(this, EventArgs.Empty);
        }

        private void toolStripButtonEdit_Click(object sender, EventArgs e)
        {
            EditRequested?.Invoke(this, EventArgs.Empty);
        }

        private void toolStripButtonDelete_Click(object sender, EventArgs e)
        {
            DeleteRequested?.Invoke(this, EventArgs.Empty);
        }

        private void smartGrid_DoubleClick(object sender, EventArgs e)
        {
            int row = smartGrid.Row;
            if (row < smartGrid.Rows.Fixed || row >= smartGrid.Rows.Count) return;

            if (DialogMode)
            {
                selectedItem = smartGrid.Rows[row].DataSource as User;
                ItemDoubleClicked?.Invoke(this, EventArgs.Empty);
            }
            else
            {
                EditRequested?.Invoke(this, EventArgs.Empty);
            }
        }

        private void smartGrid_GetUnboundValue(object sender, C1.Win.FlexGrid.UnboundValueEventArgs e)
        {
            if (smartGrid.Rows[e.Row].DataSource is not User user) return;

            switch (smartGrid.Cols[e.Col].Name)
            {
                case "Abbrev":
                    e.Value = user.UserSymbol;
                    break;
                case "Name":
                    e.Value = user.Contragent == null ? user.UserName : user.Contragent.Name;
                    break;
            }
        }

        #endregion
    }
}
