using GrpcWinForms.Controls.PermissionManager;
using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.Department;
using GrpcWinForms.Objects.Departaments.Presenters;
using GrpcWinForms.Objects.Departaments.Views;
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Windows.Forms;

namespace GrpcWinForms.Objects.Departaments.Forms
{
    public partial class DepartamentsForm : Form, IDepartamentsView
    {
        // локальная коллекция для привязки
        private BindingList<Department> departments;
        private Department selectedItem;
        private readonly DepartamentsPresenter _presenter;

        public event EventHandler LoadView;

        protected override string? RightCode => GlobalRights.Departments;

        /// <summary>«Редактировать» остаётся: без права карточка открывается для просмотра.</summary>
        protected override void ApplyRights(bool canEdit)
        {
            toolStripButtonNew.Enabled = canEdit;
            toolStripButtonDouble.Enabled = canEdit;
            toolStripButtonDelete.Enabled = canEdit;
        }

        public DepartamentsForm()
        {
            InitializeComponent();
            _presenter = new DepartamentsPresenter(this);
        }

        // IDepartamentsView реализация
        public string ShortFilter => tShort.Text;
        public bool DialogMode { get; set; } = false;
        public BindingList<Department> Departments
        {
            set
            {
                departments = value;
                gridDepartments.BindList(departments);
            }
        }

        public Department SelectedItem
        {
            // В справочнике — текущая строка, в режиме выбора — выбранная двойным щелчком
            get => DialogMode ? selectedItem : gridDepartments.ItemAt<Department>(gridDepartments.Row);
            set => selectedItem = value;
        }

        public int RowSel => gridDepartments.RowSel;
        public IList<int> SelectedRows => gridDepartments.SelectedRows;

        public IList<Department> CheckedDepartments => gridDepartments.MarkedItems<Department>();

        /// <summary>Индекс в списке по номеру строки данных грида (при сортировке они не совпадают).</summary>
        private int ListIndex(int index) => gridDepartments.IndexOfRow(departments, index + gridDepartments.Rows.Fixed);

        public void InsertDepartmentAt(int index, Department department)
        {
            if (departments == null) departments = new BindingList<Department>();
            int at = ListIndex(index);
            departments.Insert(at < 0 ? 0 : at, department);
            gridDepartments.Row = gridDepartments.RowSel;
        }

        public void RemoveDepartmentAt(int index)
        {
            if (departments == null) return;
            int at = ListIndex(index);
            if (at >= 0) departments.RemoveAt(at);
        }

        public void ReplaceDepartmentAt(int index, Department department)
        {
            if (departments == null) return;
            int at = ListIndex(index);
            if (at >= 0) departments[at] = department;
        }

        public void BeginUpdate() => gridDepartments.BeginUpdate();
        public void EndUpdate() => gridDepartments.EndUpdate();
        public void ShowMessage(string message) => MessageBox.Show(message);

        public void CloseWithOk()
        {
            this.DialogResult = DialogResult.OK;
            this.Close();
        }

        // UI события — делегируем в презентер
        private void DepartamentsForm_Load(object sender, EventArgs e)
        {
            LoadView?.Invoke(this, EventArgs.Empty);
        }

        private void toolStripButtonRefresh_Click(object sender, EventArgs e)
        {
            _ = _presenter.RefreshAsync();
        }

        private void toolStripButtonNew_Click(object sender, EventArgs e)
        {
            _ = _presenter.NewAsync();
        }

        private void toolStripButtonDouble_Click(object sender, EventArgs e)
        {
            _ = _presenter.DoubleAsync();
        }

        private void toolStripButtonEdit_Click(object sender, EventArgs e)
        {
            _ = _presenter.EditAsync();
        }

        private void toolStripButtonDelete_Click(object sender, EventArgs e)
        {
            _ = _presenter.DeleteAsync();
        }

        private void smartGrid_DoubleClick(object sender, EventArgs e)
        {
            if (gridDepartments.ItemAt<object>(gridDepartments.MouseRow) == null) return;       // заголовок, итоги или пустое место
            // определяем выбранную запись
            int row = gridDepartments.Row;
            if (row >= gridDepartments.Rows.Fixed)
                selectedItem = gridDepartments.ItemAt<Department>(row);

            _presenter.OnGridDoubleClick();
        }
    }
}
