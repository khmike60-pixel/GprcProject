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

        public bool DialogMode { get; set; }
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

        public LocationsForm()
        {
            InitializeComponent();
            _presenter = new LocationsPresenter(this);
        }

        private async void LocationsForm_Load(object sender, EventArgs e)
        {
            await RefreshTree();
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
