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
    /// <summary>
    /// Субъекты прав, их роли и итоговые права. В локальных правах субъект — пользователь + склад + своя
    /// организация, в глобальных — только пользователь.
    /// </summary>
    public partial class SubjectsManagerForm : Form, ISubjectsManagerView
    {
        private static readonly string[] MassEditColumns = { nameof(SubjectModel.Location), nameof(SubjectModel.OurCompany) };

        private BindingList<SubjectModel> _subjects = new();
        private BindingList<SubjectRoleModel> _roles = new();

        public event Action? OnLoad;
        public event Action? OnAdd;
        public event Action<SubjectModel>? OnDuplicate;
        public event Action<SubjectModel>? OnEdit;
        public event Action<SubjectModel>? OnDelete;
        public event Action<IReadOnlyList<SubjectModel>, int?, int?>? OnMassEdit;
        public event Action? OnRefresh;
        public event Action? OnRefreshRights;
        public event Action? OnSubjectSelChange;
        public event Action<int, bool>? OnSetRole;

        private readonly string _rightCode;
        private bool _canEdit;

        /// <summary>Чьи субъекты: локальные или глобальные.</summary>
        public RightsScope Scope { get; }

        private SubjectModel? Current => gridSubjects.ItemAt<SubjectModel>(gridSubjects.Row);

        public int CurrentSubjectId => Current?.Id ?? 0;

        /// <param name="rightCode">Объект прав самой формы.</param>
        public SubjectsManagerForm(string rightCode, RightsScope scope)
        {
            _rightCode = rightCode;
            Scope = scope;

            InitializeComponent();
            Text = $"Субъекты прав ({scope.Title})";
            SetCanEdit(false);          // до чтения прав

            if (scope.IsGlobal)
                foreach (string name in MassEditColumns) gridSubjects.Cols[name].Visible = false;

            // Правая кнопка → «Массовое изменение» склада и организации. Правка в ячейках при этом закрыта:
            // меняют в форме субъекта
            if (!scope.IsGlobal) gridSubjects.MassEditColumns = MassEditColumns;
            gridSubjects.MassEdit += gridSubjects_MassEdit;
            gridSubjects.BeforeEdit += (s, e) => e.Cancel = true;

            gridRoles.Cols["Name"].AllowEditing = false;
            rightsGrid.RefreshRequested += () => OnRefreshRights?.Invoke();

            _ = new SubjectsManagerPresenter(this, new SubjectsService(scope.DbName));
        }

        private void SetCanEdit(bool canEdit)
        {
            _canEdit = canEdit;
            btnAdd.Enabled = canEdit;
            btnDuplicate.Enabled = canEdit;
            btnEdit.Enabled = canEdit;
            btnDelete.Enabled = canEdit;
            gridSubjects.AllowEditing = canEdit;        // от него зависит «Массовое изменение»
            gridRoles.AllowEditing = canEdit;
        }

        #region ISubjectsManagerView

        public void ShowSubjects(IEnumerable<SubjectModel> subjects, int currentId)
        {
            _subjects = new BindingList<SubjectModel>(subjects.ToList());
            gridSubjects.BindList(_subjects);
            foreach (Column column in gridSubjects.Cols) column.AllowEditing = MassEditColumns.Contains(column.Name);

            int row = gridSubjects.RowOf(_subjects.FirstOrDefault(s => s.Id == currentId));
            if (row >= 0) gridSubjects.Row = row;
            else if (_subjects.Count > 0) gridSubjects.Row = gridSubjects.Rows.Fixed;
        }

        public void InsertSubject(SubjectModel subject) => gridSubjects.InsertBeforeCurrent(_subjects, subject);

        public void UpdateSubject(SubjectModel subject)
        {
            SubjectModel? shown = _subjects.FirstOrDefault(s => s.Id == subject.Id);
            if (shown != null) gridSubjects.ReplaceItem(_subjects, shown, subject);
        }

        public void UpdateSubjects(IReadOnlyCollection<SubjectModel> subjects)
        {
            var saved = subjects.ToDictionary(s => s.Id);
            gridSubjects.ReplaceItems(_subjects, _subjects
                .Where(s => saved.ContainsKey(s.Id)).Select(s => (s, saved[s.Id])).ToList());
        }

        public void RemoveSubject(int id) => gridSubjects.RemoveItems(_subjects, _subjects.Where(s => s.Id == id).ToList());

        public void ShowRoles(IEnumerable<SubjectRoleModel> roles)
        {
            int currentId = gridRoles.ItemAt<SubjectRoleModel>(gridRoles.Row)?.Id ?? 0;
            _roles = new BindingList<SubjectRoleModel>(roles.ToList());
            gridRoles.BindList(_roles);

            int row = gridRoles.RowOf(_roles.FirstOrDefault(r => r.Id == currentId));
            if (row >= 0) gridRoles.Row = row;
        }

        public void ResetRole(int roleId, bool assigned)
        {
            SubjectRoleModel? shown = _roles.FirstOrDefault(r => r.Id == roleId);
            if (shown != null)
                gridRoles.ReplaceItem(_roles, shown, new SubjectRoleModel { Id = shown.Id, Name = shown.Name, IsAssigned = assigned });
        }

        public void SetLevels(IEnumerable<RightValueValue> levels) => rightsGrid.SetLevels(levels);

        public void ShowRights(IReadOnlyList<RoleRightTreeModel> rights)
        {
            lblRights.Text = Current is { IsAdmin: true }
                ? "Итоговые права — администратор: права не проверяются"
                : "Итоговые права (наибольшее по всем ролям)";
            rightsGrid.ShowRights(rights);
        }

        #endregion

        #region События формы

        private async void SubjectsManagerForm_Load(object? sender, EventArgs e)
        {
            SetCanEdit(await Rights.CanEditAsync(this, _rightCode));
            if (IsDisposed) return;
            OnLoad?.Invoke();
        }

        private void btnAdd_Click(object? sender, EventArgs e) => OnAdd?.Invoke();

        private void btnDuplicate_Click(object? sender, EventArgs e)
        {
            if (Current is { } subject) OnDuplicate?.Invoke(subject);
        }

        private void btnEdit_Click(object? sender, EventArgs e)
        {
            if (Current is { } subject) OnEdit?.Invoke(subject);
        }

        private void btnDelete_Click(object? sender, EventArgs e)
        {
            if (Current is { } subject) OnDelete?.Invoke(subject);
        }

        /// <summary>Значение ячейки, по которой щёлкнули (она текущая), — помеченным субъектам.</summary>
        private void gridSubjects_MassEdit(object? sender, SmartLib.MassEditEventArgs e)
        {
            if (Current is not { } source) return;
            List<SubjectModel> subjects = e.Rows
                .Select(r => gridSubjects.ItemAt<SubjectModel>(r)).OfType<SubjectModel>().ToList();
            bool isLocation = e.Column.Name == nameof(SubjectModel.Location);
            OnMassEdit?.Invoke(subjects, isLocation ? source.LocationId : null, isLocation ? null : source.OurCompanyId);
        }

        private void btnRefresh_Click(object? sender, EventArgs e) => OnRefresh?.Invoke();

        private void gridSubjects_SelChange(object? sender, EventArgs e) => OnSubjectSelChange?.Invoke();

        private void gridSubjects_DoubleClick(object? sender, EventArgs e)
        {
            if (!_canEdit) return;
            HitTestInfo hit = gridSubjects.HitTest(gridSubjects.PointToClient(Control.MousePosition));
            if (gridSubjects.ItemAt<SubjectModel>(hit.Row) is { } subject) OnEdit?.Invoke(subject);
        }

        private void gridRoles_AfterEdit(object? sender, RowColEventArgs e)
        {
            if (gridRoles.ItemAt<SubjectRoleModel>(e.Row) is { } role) OnSetRole?.Invoke(role.Id, role.IsAssigned);
        }

        #endregion
    }
}
