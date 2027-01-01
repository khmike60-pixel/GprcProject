using GrpcWinForms.Controls.PermissionManager;
using GrpcCommonNet.Library.Common;
using GrpcWinForms.Objects.Locations.Models;
using GrpcWinForms.Objects.Locations.Presenters;
using SmartLib;
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Data;
using System.Drawing;
using System.Linq;
using System.Text;
using System.Text.Json;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace GrpcWinForms.Objects.Locations.Views
{
    public partial class LocationsForm : Form, ILocations
    {
        private LocationsPresenter _presenter;

        /// <summary>
        /// Режим выбора (форма открыта модально): видны страны и города, кнопка «Выбрать»,
        /// двойной щелчок и Enter выбирают текущую строку и закрывают форму с DialogResult.OK.
        /// </summary>
        public bool DialogMode { get; set; }

        /// <summary>Режим выбора только страны: регионы и города не показываются, тип не меняется. Задаётся до показа.</summary>
        [Browsable(false)]
        [DesignerSerializationVisibility(DesignerSerializationVisibility.Hidden)]
        public bool CountriesOnly { get; set; }

        /// <summary>Выбранная страна или город (в режиме выбора).</summary>
        public Location? SelectedLocation { get; private set; }
        public Location CurrentLocation 
        {
            get 
            {
                if (grid.Row < grid.Rows.Fixed) return null;
                TreeLocation treeItem = grid.Rows[grid.Row].Node.Key as TreeLocation;
                return treeItem.Location;
            }
            set
            { 
                if (grid.Row < grid.Rows.Fixed || value == null) return;
                if (grid.Rows[grid.Row].Node.Key is not TreeLocation treeItem) return;
                treeItem.Location = value;
                treeItem.Name = value.Name;
                grid[grid.Row, grid.Tree.Column] = value.Name;
            }
        }

        public BindingList<Location> Locations { get; set; }

        // Склады и места хранения — в форме «Склады и места хранения» (WarehousesForm)
        public LocationType Type =>
            cbType.SelectedIndex == 1 ? LocationType.LocationCity : LocationType.LocationCountry;

        public SmartGrid Grid { get => grid; set => grid = value; }

        public string TextString => txtName.Text;

        protected override string? RightCode => GlobalRights.Locations;

        /// <summary>«Редактировать» остаётся: без права карточка открывается для просмотра.</summary>
        protected override void ApplyRights(bool canEdit)
        {
            btnNew.Enabled = canEdit;
            btnDouble.Enabled = canEdit;
            btnDelete.Enabled = canEdit;
            btnMove.Enabled = canEdit;
        }

        public LocationsForm()
        {
            InitializeComponent();
            _presenter = new LocationsPresenter(this);

            grid.DoubleClick += async (s, e) =>
            {
                if (grid.ItemAt<object>(grid.MouseRow) == null) return;       // заголовок, итоги или пустое место
                if (DialogMode) SelectAndClose();
                else if (CurrentLocation != null) await _presenter.Edit_Location();
            };
            grid.KeyDown += (s, e) =>
            {
                if (!DialogMode || e.KeyCode != Keys.Enter || e.Modifiers != Keys.None) return;
                e.Handled = true;
                e.SuppressKeyPress = true;
                SelectAndClose();
            };
        }

        private async void LocationsForm_Load(object sender, EventArgs e)
        {
            if (DialogMode)
            {
                // Выбор страны или города: правка справочника в этом режиме не нужна
                btnNew.Visible = btnDouble.Visible = btnEdit.Visible = btnDelete.Visible = btnMove.Visible = false;
                btnSelect.Visible = true;
                grid.KeyActionEnter = C1.Win.FlexGrid.KeyActionEnum.None;
                cbType.SelectedIndex = CountriesOnly ? 0 : 1;     // регионы и города (страны — их предки)
                if (CountriesOnly)
                {
                    lType.Visible = cbType.Visible = false;
                    Text = "Выбор страны";
                }
            }
            await RefreshTree();
        }

        private void btnSelect_Click(object sender, EventArgs e) => SelectAndClose();

        /// <summary>Запоминает текущую строку и закрывает форму (только в режиме выбора).</summary>
        private void SelectAndClose()
        {
            if (!DialogMode) return;
            Location? current = CurrentLocation;
            if (current == null)
            {
                MessageBox.Show(this, "Выберите страну, регион или город.", Text);
                return;
            }
            if (CountriesOnly && current.Type != LocationType.LocationCountry)
            {
                MessageBox.Show(this, "Выберите страну.", Text);
                return;
            }
            SelectedLocation = current;
            DialogResult = DialogResult.OK;
            Close();
        }

        private async void btnMove_Click(object sender, EventArgs e)
        {
            await _presenter.Move_Location();
        }

        private async void btnRefresh_Click(object sender, EventArgs e)
        {
            await RefreshTree();
        }

        // Уровни считаются только после того, как дерево построено
        public async Task RefreshTree()
        {
            await _presenter.Refresh();
            Level();
        }

        private async void btnNew_Click(object sender, EventArgs e)
        {
            await _presenter.New_Location();
        }

        private void btnDouble_Click(object sender, EventArgs e)
        {
            _presenter.Double_Location();
        }

        private async void btnEdit_Click(object sender, EventArgs e)
        {
            if (CurrentLocation == null) return;

            await _presenter.Edit_Location();
        }

        private async void btnDelete_Click(object sender, EventArgs e)
        {
            await _presenter.Delete_Location();
        }

        private void btnLevels_Click(object sender, EventArgs e)
        {
        }

        private void btnPath_Click(object sender, EventArgs e)
        {
            _presenter.Path_Location(btnPath.Checked);
        }

        private void Level()
        {
            // Уровни 1..глубина дерева (как в формах товаров и типов документов)
            int maxLevel = grid.GetDepth();
            btnLevels.DropDownItems.Clear();

            for (int i = 1; i <= maxLevel; i++)
            {
                var levelItem = new ToolStripMenuItem($"Уровень {i}");
                int level = i; // Локальная копия для замыкания
                levelItem.Click += (s, e) =>
                {
                    grid.BeginUpdate();
                    grid.ExpandByLevel(level);
                    grid.EndUpdate();
                };
                btnLevels.DropDownItems.Add(levelItem);
            }
        }
    }
}
