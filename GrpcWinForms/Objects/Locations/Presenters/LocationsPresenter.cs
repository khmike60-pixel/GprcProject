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

            using LocationForm form = new() { CurrentLocation = original, ViewOnly = !_view.CanEdit };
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

        /// <summary>
        /// Перенос помеченных регионов и городов (если пометок нет — текущего) в другую страну,
        /// регион или город (выбирается в форме выбора). Если помечены и город, и вложенный в него,
        /// переносится только верхний — вложенный переедет вместе с ним. В регион или город,
        /// в котором есть склады, переносить нельзя — это проверяет сервер (Location__CheckParent).
        /// </summary>
        public async Task Move_Location()
        {
            List<Location> marked = MarkedLocations();
            if (marked.Count == 0)
            {
                MessageBox.Show(Owner, "Выберите регион или город, который нужно перенести.", "Перенос",
                    MessageBoxButtons.OK, MessageBoxIcon.Information);
                return;
            }
            if (marked.Any(l => l.Type != LocationType.LocationCity))
            {
                MessageBox.Show(Owner, "Переносить можно только регионы и города (страны не переносятся). Снимите пометку со стран.",
                    "Перенос", MessageBoxButtons.OK, MessageBoxIcon.Information);
                return;
            }

            // Вложенный в другой помеченный — переедет вместе с ним
            var markedIds = marked.Select(l => l.Id).ToHashSet();
            List<Location> moving = marked
                .Where(l => !(l.Ids ?? string.Empty).Split(',', StringSplitOptions.RemoveEmptyEntries)
                    .Any(part => int.TryParse(part.Trim(), out int id) && id != l.Id && markedIds.Contains(id)))
                .ToList();

            Location? target;
            using (var picker = new LocationsForm { DialogMode = true, StartPosition = FormStartPosition.CenterParent })
            {
                picker.Text = moving.Count == 1 ? $"Куда перенести «{moving[0].Name}»" : $"Куда перенести {moving.Count} регионов и городов";
                if (picker.ShowDialog(Owner) != DialogResult.OK) return;
                target = picker.SelectedLocation;
            }
            if (target == null) return;
            moving.RemoveAll(l => l.ParentId == target.Id);        // уже там
            if (moving.Count == 0) return;

            string what = moving.Count == 1
                ? $"«{moving[0].Name}»"
                : $"{moving.Count} регионов и городов ({string.Join(", ", moving.Take(5).Select(l => l.Name))}{(moving.Count > 5 ? ", …" : "")})";
            if (MessageBox.Show(Owner, $"Перенести {what} в «{target.Names}»?", "Перенос",
                    MessageBoxButtons.YesNo, MessageBoxIcon.Question) != DialogResult.Yes) return;

            // Каждый переносится отдельно: ошибка одного не мешает остальным
            var errors = new List<string>();
            Utils.SetBusy(true, _view.Grid);
            try
            {
                foreach (Location location in moving)
                {
                    try
                    {
                        await LocationsRepository.SaveAsync(new Location { Id = location.Id, ParentId = target.Id });
                    }
                    catch (Exception ex)
                    {
                        errors.Add($"«{location.Name}»: {ex.Message}");
                    }
                }
            }
            finally
            {
                Utils.SetBusy(false, _view.Grid);
            }

            _view.Grid.SelectedRows?.Clear();                     // индексы строк после перестроения дерева другие
            await _view.RefreshTree();
            SelectRow(moving[0].Id);

            if (errors.Count > 0)
                MessageBox.Show(Owner, (errors.Count == moving.Count ? "Не перенесено:" : "Перенесены не все:")
                    + Environment.NewLine + string.Join(Environment.NewLine, errors),
                    "Перенос", MessageBoxButtons.OK, MessageBoxIcon.Warning);
        }

        /// <summary>Помеченные строки дерева, если пометок нет — текущая строка (корень «...» не входит).</summary>
        private List<Location> MarkedLocations()
        {
            SmartGrid grid = _view.Grid;
            var rows = new SortedSet<int>();
            if (grid.SelectedRows != null)
                foreach (int r in grid.SelectedRows) rows.Add(r);
            if (rows.Count == 0 && grid.Row >= grid.Rows.Fixed) rows.Add(grid.Row);

            return rows
                .Where(r => r >= grid.Rows.Fixed && r < grid.Rows.Count)
                .Select(r => (grid.Rows[r].Node?.Key as TreeLocation)?.Location)
                .Where(l => l != null)
                .Select(l => l!)
                .ToList();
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
