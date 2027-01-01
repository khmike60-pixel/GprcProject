using C1.Win.FlexGrid;
using GrpcCommonNet.Library.Common;
using GrpcWinForms.Controls.PermissionManager;
using GrpcWinForms.Controls.UserPermissionsUI.Models;
using GrpcWinForms.Controls.UserPermissionsUI.Presenters;
using GrpcWinForms.Controls.UserPermissionsUI.Services.Implementaions;
using GrpcWinForms.Controls.UserPermissionsUI.Views.Interfaces;
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Linq;
using System.Windows.Forms;

namespace GrpcWinForms.Controls.UserPermissionsUI.Views.Forms
{
    /// <summary>Роли и их права. Всё сохраняется сразу после правки ячейки.</summary>
    public partial class RolesManagerForm : Form, IRolesManagerView
    {
        private BindingList<RoleModel> _roles = new();

        public RolesManagerViewMode ViewMode { get; }

        public event Action? OnLoad;
        public event Action? OnAddRole;
        public event Action? OnRefreshRoles;
        public event Action? OnRefreshRights;
        public event Action? OnRoleSelChange;
        public event Action<int>? OnDuplicateRole;
        public event Action<RoleModel>? OnDeleteRole;
        public event Action<RoleModel>? OnEditRole;
        public event Action<RoleRightTreeModel, bool>? OnEditRight;

        private readonly string _rightCode;

        /// <summary>Чьи роли: локальные или глобальные.</summary>
        public RightsScope Scope { get; }

        /// <summary>Текущая роль; в режиме выбора — выбранная.</summary>
        public RoleModel? CurrentRole => RolesGrid.ItemAt<RoleModel>(RolesGrid.Row);

        public int CurrentRoleId => CurrentRole?.Id ?? 0;

        /// <param name="rightCode">Объект прав самой формы.</param>
        public RolesManagerForm(string rightCode, RightsScope scope, RolesManagerViewMode viewMode = RolesManagerViewMode.Default)
        {
            _rightCode = rightCode;
            Scope = scope;
            ViewMode = viewMode;

            InitializeComponent();
            Text = $"Роли ({scope.Title})";
            SetCanEdit(false);          // до чтения прав
            if (ViewMode == RolesManagerViewMode.SelectRole) SetSelectMode();

            _roleRightsGrid.RightEdited += (right, levelChanged) => OnEditRight?.Invoke(right, levelChanged);
            _roleRightsGrid.RefreshRequested += () => OnRefreshRights?.Invoke();

            _ = new RolesManagerPresenter(this, new RolesService(scope.DbName));
        }

        private void SetCanEdit(bool canEdit)
        {
            AddRole.Enabled = canEdit;
            DuplicateRole.Enabled = canEdit;
            DeleteRole.Enabled = canEdit;
            CheckRole.Enabled = canEdit;
            ApproveRole.Enabled = canEdit;
            RolesGrid.AllowEditing = canEdit && ViewMode == RolesManagerViewMode.Default;
            _roleRightsGrid.ReadOnly = !canEdit;
        }

        /// <summary>Режим выбора: только список ролей, выбор — двойным щелчком.</summary>
        private void SetSelectMode()
        {
            RolesGrid.AllowEditing = false;

            c1SplitterPanel2.Collapsible = false;
            c1SplitterPanel2.Enabled = false;
            c1SplitterPanel2.Visible = false;

            foreach (ToolStripButton button in tsRoles.Items.OfType<ToolStripButton>())
                button.Visible = button == RefreshRole;
        }

        #region IRolesManagerView

        public void ShowRoles(IEnumerable<RoleModel> roles, int currentId)
        {
            _roles = new BindingList<RoleModel>(roles.ToList());
            RolesGrid.BindList(_roles);

            int row = RolesGrid.RowOf(_roles.FirstOrDefault(r => r.Id == currentId));
            if (row >= 0) RolesGrid.Row = row;
            else if (_roles.Count > 0) RolesGrid.Row = RolesGrid.Rows.Fixed;
        }

        public void InsertRole(RoleModel role) => RolesGrid.InsertBeforeCurrent(_roles, role);

        public void UpdateRole(RoleModel role)
        {
            RoleModel? shown = _roles.FirstOrDefault(r => r.Id == role.Id);
            if (shown != null) RolesGrid.ReplaceItem(_roles, shown, role);
        }

        public void RemoveRole(int id) => RolesGrid.RemoveItems(_roles, _roles.Where(r => r.Id == id).ToList());

        public void SetLevels(IEnumerable<RightValueValue> levels) => _roleRightsGrid.SetLevels(levels);

        public void ShowRights(IReadOnlyList<RoleRightTreeModel> rights) => _roleRightsGrid.ShowRights(rights);

        public void UpdateRights(IEnumerable<RoleRightTreeModel> rights) => _roleRightsGrid.UpdateRights(rights);

        public void ResetRight(int id) => _roleRightsGrid.ResetRight(id);

        public int NestedSections(int id) => _roleRightsGrid.NestedSections(id);

        #endregion

        #region События формы

        private async void RolesManagerForm_Load(object? sender, EventArgs e)
        {
            SetCanEdit(await Rights.CanEditAsync(this, _rightCode));
            if (IsDisposed) return;
            OnLoad?.Invoke();
        }

        private void AddRole_Click(object? sender, EventArgs e) => OnAddRole?.Invoke();

        private void DuplicateRole_Click(object? sender, EventArgs e)
        {
            if (CurrentRole is { } role) OnDuplicateRole?.Invoke(role.Id);
        }

        private void DeleteRole_Click(object? sender, EventArgs e)
        {
            if (CurrentRole is { } role) OnDeleteRole?.Invoke(role);
        }

        private void RefreshRole_Click(object? sender, EventArgs e) => OnRefreshRoles?.Invoke();

        private void ApproveRole_Click(object? sender, EventArgs e)
        {
            if (CurrentRole?.Copy() is not { } role) return;
            role.IsApproved = !role.IsApproved;
            OnEditRole?.Invoke(role);
        }

        private void CheckRole_Click(object? sender, EventArgs e)
        {
            if (CurrentRole?.Copy() is not { } role) return;
            if (role.IsApproved)
            {
                MessageBox.Show("Роль утверждена: сначала снимите утверждение.", "Проверка роли",
                    MessageBoxButtons.OK, MessageBoxIcon.Information);
                return;
            }
            role.IsChecked = !role.IsChecked;
            OnEditRole?.Invoke(role);
        }

        private void RolesGrid_SelChange(object? sender, EventArgs e) => OnRoleSelChange?.Invoke();

        /// <summary>В списке правятся только наименование и признак «по умолчанию»; отметки — кнопками.</summary>
        private void RolesGrid_BeforeEdit(object? sender, RowColEventArgs e)
        {
            if (RolesGrid.Cols[e.Col].Name is not ("Name" or "IsDefault") || RolesGrid.ItemAt<RoleModel>(e.Row) == null)
                e.Cancel = true;
        }

        private void RolesGrid_AfterEdit(object? sender, RowColEventArgs e)
        {
            // Грид уже записал новое значение в роль; при ошибке прежнее вернёт презентер
            if (RolesGrid.ItemAt<RoleModel>(e.Row) is { } role) OnEditRole?.Invoke(role.Copy());
        }

        private void RolesGrid_DoubleClick(object? sender, EventArgs e)
        {
            if (RolesGrid.ItemAt<object>(RolesGrid.MouseRow) == null) return;       // заголовок, итоги или пустое место
            if (ViewMode != RolesManagerViewMode.SelectRole || CurrentRole == null) return;
            DialogResult = DialogResult.OK;
            Close();
        }

        #endregion
    }
}
