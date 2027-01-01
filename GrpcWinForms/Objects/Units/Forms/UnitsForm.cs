using GrpcWinForms.Controls.PermissionManager;
using C1.Win.FlexGrid;
using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.Unit;
using GrpcWinForms.GrpcUtils;
using GrpcWinForms.Models;
using GrpcWinForms.Objects.Units.Forms;
using GrpcWinForms.Objects.Units.Presenters;
using GrpcWinForms.Objects.Units.Views;
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace GrpcWinForms.Objects.Units.Forms
{
    public partial class UnitsForm : Form, IUnitsView
    {
        private BindingList<Unit> units;
        private readonly UnitsPresenter _presenter;

        protected override string? RightCode => GlobalRights.Units;

        /// <summary>«Редактировать» остаётся: без права карточка открывается для просмотра.</summary>
        protected override void ApplyRights(bool canEdit)
        {
            toolStripButtonNew.Enabled = canEdit;
            toolStripButtonDouble.Enabled = canEdit;
            toolStripButtonDelete.Enabled = canEdit;
        }

        public UnitsForm()
        {
            InitializeComponent();
            _presenter = new UnitsPresenter(this);
        }

        private async void UnitsForm_Load(object sender, EventArgs e)
        {
            await _presenter.RefreshUnitAsync();
        }

        public string FilterName => textBoxName.Text;
        public bool ShowAll => checkBoxAll.Checked;

        public BindingList<Unit> Units
        {
            get => units;
            set => units = value;
        }

        public void SetUnitsSource(BindingList<Unit> units)
        {
            this.units = units;
            smartGrid.BindList(units);
        }

        public void ShowMessage(string message) => MessageBox.Show(message);

        public int GetCurrentRowSelRaw() => smartGrid.RowSel;
        public int GetRowsFixed() => smartGrid.Rows.Fixed;
        public IList<int> GetSelectedRows()
        {
            var list = new List<int>();
            foreach (var i in smartGrid.SelectedRows) list.Add(Convert.ToInt32(i));
            return list;
        }
        public void BeginGridUpdate() => smartGrid.BeginUpdate();
        public void EndGridUpdate() => smartGrid.EndUpdate();
        public void SetSelectedRows(IList<int> rows) => smartGrid.SelectedRows = rows is List<int> list ? list : new List<int>(rows);
        // index — индекс в списке units (не номер строки грида: при сортировке они не совпадают)
        public void RemoveAt(int index) { if (index >= 0 && index < units.Count) units.RemoveAt(index); }
        public void InsertAt(int index, Unit unit) => units.Insert(Math.Clamp(index, 0, units.Count), unit);
        public void UpdateAt(int index, Unit unit) { if (index >= 0 && index < units.Count) units[index] = unit; }

        /// <summary>Индекс в списке записи текущей строки; -1 — строка не выбрана.</summary>
        private int CurrentIndex => smartGrid.IndexOfRow(units, smartGrid.RowSel);

        private void toolStripButtonRefresh_Click(object sender, EventArgs e)
        {
            _ = _presenter.RefreshUnitAsync();
        }

        private async void toolStripButtonNew_Click(object sender, EventArgs e) => await AddUnitAsync(new Unit());

        /// <summary>Копия текущей записи: карточка открывается заполненной, сохраняется как новая.</summary>
        private async void toolStripButtonDouble_Click(object sender, EventArgs e)
        {
            int index = CurrentIndex;
            if (index < 0) return;
            Unit copy = units[index].Clone();
            copy.Id = 0;
            await AddUnitAsync(copy);
        }

        private async Task AddUnitAsync(Unit unit)
        {
            using var form = new UnitForm { IsTypeInsert = true, EditUnit = unit };
            if (form.ShowDialog(this) != DialogResult.OK) return;

            await _presenter.CreateUnitAsync(form.EditUnit, CurrentIndex);
            smartGrid.Row = smartGrid.RowSel;       // восстановление выбора
        }

        private void smartGrid_DoubleClick(object sender, EventArgs e)
        {
            if (smartGrid.ItemAt<Unit>(smartGrid.MouseRow) != null) toolStripButtonEdit_Click(sender, e);
        }

        private async void toolStripButtonEdit_Click(object sender, EventArgs e)
        {
            int rowselIndex = CurrentIndex;
            if (rowselIndex < 0) return;
            Unit unit = units[rowselIndex];

            using (var form = new UnitForm())
            {
                form.IsTypeInsert = false;
                form.ViewOnly = !CanEdit;
                form.EditUnit = unit;

                if (form.ShowDialog() == DialogResult.OK)
                {
                    await _presenter.UpdateUnitAsync(form.EditUnit, rowselIndex);
                }
                else form.Close();
            }
        }

        private async void toolStripButtonDelete_Click(object sender, EventArgs e)
        {
            int rowselIndex = CurrentIndex;
            if (rowselIndex < 0) return;
            Unit unit = units[rowselIndex];

            if (smartGrid.SelectedRows.Count == 0)
            {
                var result = MessageBox.Show("Удалить запись?", "Подтверждение", MessageBoxButtons.YesNo, MessageBoxIcon.Question);
                if (result == DialogResult.Yes)
                {
                    var response = await _presenter.DeleteUnitAsync(unit.Id, rowselIndex);
                    if (response == null || response.Result.Status != Status.Ok)
                    {
                        // сообщение уже показывается презентером
                        return;
                    }

                    // скорректировать позицию курсора
                    int rowsel = smartGrid.RowSel;
                    if (smartGrid.Rows.Count - 1 - smartGrid.Footers.Descriptions.Count > rowsel)
                        smartGrid.Row = rowsel;
                    else
                        smartGrid.Row = smartGrid.Rows.Count - 1 - smartGrid.Footers.Descriptions.Count;
                }
            }
            else
            {
                var result = MessageBox.Show($"Удалить все отмеченные записи ({smartGrid.SelectedRows.Count})?", "Подтверждение", MessageBoxButtons.YesNo, MessageBoxIcon.Question);
                if (result == DialogResult.Yes)
                {
                    List<Unit> marked = smartGrid.MarkedItems<Unit>();
                    List<int> ids = marked.Select(u => u.Id).ToList();

                    var response = await _presenter.DeleteIdsUnitAsync(ids);
                    if (response == null)
                        return;

                    var undelIds = new List<int>();
                    foreach (var item in response.UndeletedIds) undelIds.Add(Convert.ToInt32(item));

                    // Удаляем из списка только удалённые на сервере; остальные остаются помеченными
                    BeginGridUpdate();
                    foreach (Unit item in marked.Where(u => !undelIds.Contains(u.Id)))
                        units.Remove(item);
                    EndGridUpdate();

                    if (response.Result.Status != Status.Ok)
                        ShowMessage("Ошибка при удалении: " + response.Result.Message);
                    else if (response.UndeletedIds.Count > 0)
                        ShowMessage("Данные, которые не удалось удалить остались выделенными.");
                }
            }
        }
    }
}