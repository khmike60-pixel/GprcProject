using GrpcWinForms.Controls.UserPermissionsUI.Models;
using GrpcWinForms.Controls.UserPermissionsUI.Services.Interfaces;
using GrpcCommonNet.Library.Common;
using GrpcWinForms.Models;
using GrpcWinForms.Objects.Locations.Repositories;
using GrpcWinForms.Objects.WhDocuments.Models;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows.Forms;

namespace GrpcWinForms.Controls.UserPermissionsUI.Views.Forms
{
    /// <summary>
    /// Субъект прав: пользователь, склад и своя организация. Сохраняет сама; при ошибке остаётся открытой с
    /// введёнными значениями.
    /// </summary>
    public partial class SubjectForm : Form
    {
        private readonly ISubjectsService _service;
        private readonly bool _isGlobal;        // субъект — только пользователь
        private readonly int _id;               // 0 — новый
        private readonly int _copyFromId;       // чьи роли получит новый
        private int _locationId;                // склад, город, регион или страна; 0 — любой склад

        /// <summary>Сохранённый субъект.</summary>
        public SubjectModel? Saved { get; private set; }

        /// <param name="subject">Что меняем; null — новый субъект.</param>
        /// <param name="source">Образец для нового: его значения и роли.</param>
        public SubjectForm(ISubjectsService service, RightsScope scope, SubjectModel? subject, SubjectModel? source)
        {
            _service = service;
            _isGlobal = scope.IsGlobal;
            _id = subject?.Id ?? 0;
            _copyFromId = subject == null ? source?.Id ?? 0 : 0;

            InitializeComponent();
            if (_isGlobal) HideLocationAndCompany();

            Text = _id > 0 ? "Субъект прав" : _copyFromId > 0 ? "Новый субъект прав (роли как у образца)" : "Новый субъект прав";
            sbUser.AddColumn("Name", "Пользователь").AddColumn("Note", "Имя входа");
            sbCompany.AddColumn("Name", "Организация").AddColumn("Note", "Код");

            if ((subject ?? source) is { } shown)
            {
                // У пользователя один глобальный субъект: в копии его надо выбрать заново
                if (!_isGlobal || _id > 0) sbUser.SetSelected(shown.UserId, shown.UserName);
                _locationId = shown.LocationId;
                tbLocation.Text = shown.LocationName;
                sbCompany.SetSelected(shown.OurCompanyId, shown.OurCompanyName);
                cbAdmin.Checked = shown.IsAdmin;
            }
            sbUser.Enabled = _id == 0;          // другой пользователь — другой субъект
        }

        /// <summary>Глобальный субъект — без склада и организации: остаются пользователь и «Администратор».</summary>
        private void HideLocationAndCompany()
        {
            foreach (Control control in new Control[] { lblLocation, tbLocation, lblCompany, sbCompany }) control.Visible = false;

            int shift = cbAdmin.Top - lblLocation.Top;
            cbAdmin.Top -= shift;
            lblHint.Top -= shift;
            lblHint.Text = "Глобальные права общие с другими программами: изменения действуют и в них.";
            MinimumSize = new System.Drawing.Size(MinimumSize.Width, MinimumSize.Height - shift);
            Height -= shift;
        }

        private async void SubjectForm_Load(object? sender, EventArgs e)
        {
            string? error = null;
            btnOk.Enabled = false;
            try
            {
                using (Utils.Busy(this))
                {
                    var (users, _, companies) = await _service.GetSourcesAsync();
                    List<Location>? locations = _isGlobal ? null
                        : await LocationsRepository.ListAsync(LocationType.LocationWarehouse);
                    if (IsDisposed) return;
                    if (_id == 0) sbUser.ItemsSource = users;
                    if (locations != null)
                    {
                        ShowLocations(locations);
                        sbCompany.ItemsSource = companies;
                    }
                }
                btnOk.Enabled = true;
            }
            catch (Exception ex)
            {
                error = ex.Message;
            }
            if (error != null && !IsDisposed)
                MessageBox.Show(this, error, "Ошибка загрузки", MessageBoxButtons.OK, MessageBoxIcon.Error);
        }

        /// <summary>
        /// Дерево мест: страны, внутри них регионы и города со складами. Корня «...» нет: «любой склад» —
        /// пустое поле (кнопка «×»).
        /// </summary>
        private void ShowLocations(List<Location> locations)
        {
            tbLocation.DropDownWidth = 400;
            tbLocation.BuildTree(locations
                .Select(l => new TreePlace { Id = l.Id, ParentId = l.ParentId, Name = l.Name })
                .ToList(), false);

            if (locations.FirstOrDefault(l => l.Id == _locationId) is { } current)
                tbLocation.InitialNode = new TreePlace { Id = current.Id, Name = current.Name };

            tbLocation.TreeView.SelectionChanged += (s, e) =>
            {
                if (tbLocation.TreeView.SelectedNodes.Any() && tbLocation.SelectedNode is { } place) _locationId = place.Id;
            };
        }

        /// <summary>«×» — любой склад.</summary>
        private void tbLocation_CustomButtonClick(object? sender, EventArgs e)
        {
            if (tbLocation.DroppedDown) tbLocation.DroppedDown = false;
            // Узел снимается с выбора, чтобы его можно было выбрать снова
            foreach (var node in tbLocation.TreeView.SelectedNodes.ToList()) node.Selected = false;
            _locationId = 0;
            tbLocation.Text = string.Empty;
        }

        private async void btnOk_Click(object? sender, EventArgs e)
        {
            if (sbUser.SelectedId == 0)
            {
                MessageBox.Show(this, "Выберите пользователя.", Text, MessageBoxButtons.OK, MessageBoxIcon.Information);
                sbUser.Focus();
                return;
            }

            // Пустое поле — «любая». Набранный, но не выбранный текст за «любую» не принимаем
            if (sbCompany.SelectedId == 0 && !string.IsNullOrWhiteSpace(sbCompany.Text))
            {
                MessageBox.Show(this, $"«{sbCompany.Text}» не найдено. Выберите организацию из списка или очистите поле.", Text,
                    MessageBoxButtons.OK, MessageBoxIcon.Information);
                sbCompany.Focus();
                return;
            }

            var subject = new SubjectModel
            {
                Id = _id,
                UserId = sbUser.SelectedId,
                LocationId = _locationId,
                OurCompanyId = sbCompany.SelectedId,
                IsAdmin = cbAdmin.Checked
            };

            string? error = null;
            btnOk.Enabled = false;
            try
            {
                using (Utils.Busy(this)) Saved = await _service.SaveAsync(subject, _copyFromId);
            }
            catch (Exception ex)
            {
                error = ex.Message;
            }
            if (IsDisposed) return;
            btnOk.Enabled = true;

            if (error != null)
            {
                MessageBox.Show(this, error, "Ошибка сохранения", MessageBoxButtons.OK, MessageBoxIcon.Error);
                return;
            }
            DialogResult = DialogResult.OK;
        }
    }
}
