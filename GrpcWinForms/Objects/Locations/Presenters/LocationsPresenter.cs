using C1.Win.FlexGrid;
using GrpcCommonNet.Library.Common;
using GrpcWinForms.Models;
using GrpcWinForms.Objects.Locations.Models;
using GrpcWinForms.Objects.Locations.Repositories;
using GrpcWinForms.Objects.Locations.Views;
using SmartLib;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;
using ILocations = GrpcWinForms.Objects.Locations.Views.ILocations;

namespace GrpcWinForms.Objects.Locations.Presenters
{
    public class LocationsPresenter
    {
        private readonly ILocations _view;
        
        public LocationsPresenter(ILocations view) 
        {
            _view = view ?? throw new ArgumentNullException(nameof(view));
        }

        /// <summary>Перестраивает дерево мест; завершается, когда дерево построено.</summary>
        public async Task Refresh()
        {
            try
            {
                Utils.SetBusy(true,_view.Grid);
                
                _view.Grid.BeginInit();

                List<Location> locations = new List<Location>();
                locations = await LocationsRepository.RefreshLocation(_view.Type, _view.TextString);
                List<TreeLocation> treeLocations = new List<TreeLocation>();
                foreach (Location location in locations)
                {
                    treeLocations.Add(new TreeLocation()
                    {
                        Id = location.Id,
                        ParentId = location.ParentId,
                        Name = location.Name,
                        Location = location
                    });
                }
                _view.Grid.BuildTree(treeLocations);

            }
            catch (Exception ex)
            {
                MessageBox.Show(String.Join(Environment.NewLine,
                    ""),
                    "Ошибка",
                    MessageBoxButtons.OK, MessageBoxIcon.Error);
            }
            finally
            {
                _view.Grid.EndInit();
                Utils.SetBusy(false,_view.Grid);
            }

        }

        /// <summary>
        /// Новая запись: при типе «Страны» — страна (корень), при типе «Регионы и города» —
        /// регион или город в текущую страну или город.
        /// </summary>
        public async Task New_Location()
        {
            Location? current = _view.CurrentLocation;           // null — корень «...»
            Location? parent = null;
            LocationType type = LocationType.LocationCountry;

            if (_view.Type == LocationType.LocationCity)
            {
                if (current == null || (current.Type != LocationType.LocationCountry && current.Type != LocationType.LocationCity))
                {
                    MessageBox.Show(Owner, "Встаньте на страну или город, в который нужно добавить регион или город.",
                        "Новый регион или город", MessageBoxButtons.OK, MessageBoxIcon.Information);
                    return;
                }
                parent = current;
                type = LocationType.LocationCity;
            }

            var location = new Location
            {
                Type = type,
                ParentId = parent?.Id ?? 0,
                Parent = parent ?? new Location(),
                Names = parent?.Names ?? string.Empty,
                Data = new Google.Protobuf.WellKnownTypes.Struct()
            };
            using LocationForm form = new() { CurrentLocation = location };
            if (form.ShowDialog(Owner) != DialogResult.OK) return;

            Location created;
            Utils.SetBusy(true, _view.Grid);
            try
            {
                created = await LocationsRepository.CreateAsync(form.CurrentLocation);
            }
            catch (Exception ex)
            {
                Utils.SetBusy(false, _view.Grid);
                MessageBox.Show(Owner, ex.Message, "Не удалось создать", MessageBoxButtons.OK, MessageBoxIcon.Error);
                return;
            }
            finally
            {
                Utils.SetBusy(false, _view.Grid);
            }

            await _view.RefreshTree();
            SelectRow(created.Id);
        }

        /// <summary>Изменение текущей записи: наименование и данные (родитель не меняется).</summary>
        public async Task Edit_Location()
        {
            if (_view.Grid.Row < _view.Grid.Rows.Fixed) return;
            Location? original = _view.CurrentLocation;
            if (original == null) return;

            using LocationForm form = new() { CurrentLocation = original };
            if (form.ShowDialog(Owner) != DialogResult.OK) return;

            Location changed = form.CurrentLocation;
            changed.Id = original.Id;
            changed.ParentId = 0;                                 // 0 — родитель не меняется

            Utils.SetBusy(true, _view.Grid);
            try
            {
                _view.CurrentLocation = await LocationsRepository.SaveAsync(changed);
            }
            catch (Exception ex)
            {
                Utils.SetBusy(false, _view.Grid);
                MessageBox.Show(Owner, ex.Message, "Не удалось сохранить", MessageBoxButtons.OK, MessageBoxIcon.Error);
            }
            finally
            {
                Utils.SetBusy(false, _view.Grid);
            }
        }

        /// <summary>
        /// Удаление текущей записи. Не удаляется запись с вложенными (городами, складами) и запись,
        /// на которую ссылаются контрагенты, банки, документы и т.д.
        /// </summary>
        public async Task Delete_Location()
        {
            Location? current = _view.CurrentLocation;
            if (current == null) return;
            if (MessageBox.Show(Owner, $"Удалить «{current.Name}»?", "Удаление",
                    MessageBoxButtons.YesNo, MessageBoxIcon.Question) != DialogResult.Yes) return;

            List<int> undeleted;
            Utils.SetBusy(true, _view.Grid);
            try
            {
                undeleted = await LocationsRepository.DeleteAsync(new[] { current.Id });
            }
            catch (Exception ex)
            {
                Utils.SetBusy(false, _view.Grid);
                MessageBox.Show(Owner, ex.Message, "Не удалось удалить", MessageBoxButtons.OK, MessageBoxIcon.Error);
                return;
            }
            finally
            {
                Utils.SetBusy(false, _view.Grid);
            }

            if (undeleted.Count > 0)
            {
                MessageBox.Show(Owner, $"«{current.Name}» не удалено: в него входят другие места или на него есть ссылки (контрагенты, банки, документы и т.д.).",
                    "Удаление", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return;
            }

            await _view.RefreshTree();
            SelectRow(current.ParentId);
        }

        /// <summary>Окно-владелец для диалогов.</summary>
        private IWin32Window? Owner => _view as IWin32Window;

        /// <summary>Делает текущей строку записи с Id (если она есть в дереве).</summary>
        private void SelectRow(int id)
        {
            if (id <= 0) return;
            SmartGrid grid = _view.Grid;
            for (int r = grid.Rows.Fixed; r < grid.Rows.Count; r++)
            {
                if (grid.Rows[r].Node?.Key is not TreeLocation item || item.Id != id) continue;
                grid.Rows[r].Node.EnsureVisible();
                grid.Row = r;
                grid.ShowCell(r, Math.Max(grid.Col, grid.Cols.Fixed));
                return;
            }
        }

        public void Levels_Location()
        {
        }

        public void Path_Location(bool checked_btn)
        {
            if (!checked_btn)
            {
                _view.Grid.BeginUpdate();
                foreach (var row in _view.Grid.Rows.Cast<Row>())
                    if (row.IsNode) row.Visible = true;
                _view.Grid.EndUpdate();
            }
            else
            {
                IsolateCurrentBranch(_view.Grid);
            }

        }

        public void Double_Location()
        {

        }



        #region Внутренние методы  выделения ветки дерева
        private void IsolateCurrentBranch(SmartGrid grid)
        {
            if (grid.Row < grid.Rows.Fixed) return;

            Node selectedNode = grid.Rows[grid.Row].Node;
            if (selectedNode == null) return;

            grid.BeginUpdate();
            try
            {
                // Используем HashSet для индексов строк (самый быстрый способ в .NET 8)
                var visibleRowIndices = new HashSet<int>();

                // 1. Добавляем индекс текущей строки
                visibleRowIndices.Add(selectedNode.Row.Index);

                // 2. Добавляем индексы всех предков (вверх)
                Node parent = selectedNode.Parent;
                while (parent != null)
                {
                    visibleRowIndices.Add(parent.Row.Index);
                    parent = parent.Parent;
                }

                // 3. Добавляем индексы всех потомков (вниз)
                AddChildrenRowIndices(selectedNode, visibleRowIndices);

                // 4. Проходим по всем строкам и меняем видимость
                for (int i = grid.Rows.Fixed; i < grid.Rows.Count; i++)
                {
                    // Теперь сравниваем целые числа (индексы), это сработает на 100%
                    grid.Rows[i].Visible = visibleRowIndices.Contains(i);
                }
            }
            finally
            {
                grid.EndUpdate();
            }
        }

        private void AddChildrenRowIndices(Node node, HashSet<int> indices)
        {
            foreach (Node child in node.Nodes)
            {
                indices.Add(child.Row.Index);
                if (child.Nodes.Length > 0)
                {
                    AddChildrenRowIndices(child, indices);
                }
            }
        }

        #endregion
    }
}
