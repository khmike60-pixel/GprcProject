using GrpcCommonNet.Library.Common;
using GrpcWinForms.Controls.UserPermissionsUI.Models;
using GrpcWinForms.Controls.UserPermissionsUI.Services.Interfaces;
using GrpcWinForms.Controls.UserPermissionsUI.Views.Interfaces;
using GrpcWinForms.Models;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace GrpcWinForms.Controls.UserPermissionsUI.Presenters
{
    /// <summary>Форма «Роли»: слева роли, справа права выбранной роли. Всё сохраняется сразу.</summary>
    public class RolesManagerPresenter
    {
        private readonly IRolesManagerView _view;
        private readonly IRolesService _service;
        private readonly SemaphoreSlim _queue = new(1, 1);          // запросы идут по одному, в порядке действий
        private readonly Dictionary<int, RoleModel> _saved = new(); // роли, как они сохранены: к ним возвращает неудачная правка

        private int _shownRoleId;       // чьи права сейчас в дереве; 0 — ничьи
        private int _requestedRoleId;   // чьи права запрошены последними

        public RolesManagerPresenter(IRolesManagerView view, IRolesService service)
        {
            _view = view;
            _service = service;

            _view.OnLoad += View_OnLoad;
            _view.OnAddRole += View_OnAddRole;
            _view.OnEditRole += View_OnEditRole;
            _view.OnDuplicateRole += View_OnDuplicateRole;
            _view.OnDeleteRole += View_OnDeleteRole;
            _view.OnRefreshRoles += View_OnRefreshRoles;
            _view.OnRefreshRights += View_OnRefreshRights;
            _view.OnRoleSelChange += View_OnRoleSelChange;
            _view.OnEditRight += View_OnEditRight;
        }

        #region Роли

        private async void View_OnLoad()
        {
            if (_view.ViewMode == RolesManagerViewMode.Default)
            {
                List<RightValueValue>? levels = null;
                if (!await RunAsync(async () => levels = await _service.GetLevelsAsync(), "Ошибка загрузки")) return;
                _view.SetLevels(levels!);
            }
            await LoadRolesAsync();
        }

        private async void View_OnRefreshRoles() => await LoadRolesAsync();

        private async Task LoadRolesAsync()
        {
            int currentId = _view.CurrentRoleId;
            List<RoleModel>? roles = null;
            if (!await RunAsync(async () => roles = await _service.GetAsync(), "Ошибка загрузки")) return;

            _saved.Clear();
            foreach (RoleModel role in roles!) _saved[role.Id] = role.Copy();
            _view.ShowRoles(roles, currentId);
            await ShowRightsAsync(reload: true);
        }

        private async void View_OnAddRole()
        {
            RoleModel? added = null;
            if (await RunAsync(async () => added = await _service.AddAsync(), "Ошибка добавления")) Insert(added!);
        }

        private async void View_OnDuplicateRole(int roleId)
        {
            RoleModel? added = null;
            if (await RunAsync(async () => added = await _service.DuplicateAsync(roleId), "Ошибка копирования")) Insert(added!);
        }

        private void Insert(RoleModel role)
        {
            _saved[role.Id] = role.Copy();
            _view.InsertRole(role);
        }

        private async void View_OnEditRole(RoleModel role)
        {
            RoleModel? saved = null;
            if (!await RunAsync(async () => saved = await _service.EditAsync(role), "Ошибка редактирования", () => Restore(role.Id)))
                return;

            Store(saved!);
            if (!saved!.IsDefault) return;

            // Роль по умолчанию одна: у прежней сервер признак снял
            foreach (RoleModel other in _saved.Values.Where(r => r.IsDefault && r.Id != saved.Id).ToList())
            {
                other.IsDefault = false;
                _view.UpdateRole(other.Copy());
            }
        }

        private async void View_OnDeleteRole(RoleModel role)
        {
            if (MessageBox.Show($"Удалить роль «{role.Name}» вместе с её правами?", "Подтвердить удаление",
                    MessageBoxButtons.OKCancel, MessageBoxIcon.Question) != DialogResult.OK)
                return;

            if (!await RunAsync(() => _service.DeleteAsync(role.Id), "Ошибка удаления")) return;
            _saved.Remove(role.Id);
            _view.RemoveRole(role.Id);
            await ShowRightsAsync();
        }

        private void Store(RoleModel role)
        {
            _saved[role.Id] = role.Copy();
            _view.UpdateRole(role);
        }

        private void Restore(int roleId)
        {
            if (_saved.TryGetValue(roleId, out RoleModel? role)) _view.UpdateRole(role.Copy());
        }

        #endregion

        #region Права роли

        private async void View_OnRoleSelChange() => await ShowRightsAsync();

        private async void View_OnRefreshRights() => await ShowRightsAsync(reload: true);

        /// <summary>Права текущей роли. Пока шёл запрос, могли выбрать другую — тогда ответ не показывается.</summary>
        private async Task ShowRightsAsync(bool reload = false)
        {
            if (_view.ViewMode != RolesManagerViewMode.Default) return;

            int roleId = _view.CurrentRoleId;
            if (!reload && roleId == _requestedRoleId) return;
            _requestedRoleId = roleId;

            var rights = new List<RoleRightTreeModel>();
            if (roleId > 0 && !await RunAsync(async () => rights = await _service.GetRightsAsync(roleId), "Ошибка загрузки прав"))
            {
                if (_requestedRoleId == roleId) _requestedRoleId = 0;       // повторный выбор роли запросит снова
                rights.Clear();
                roleId = 0;
            }
            else if (_requestedRoleId != roleId) return;

            if (IsClosed) return;
            _shownRoleId = roleId;
            _view.ShowRights(rights);
        }

        private async void View_OnEditRight(RoleRightTreeModel right, bool levelChanged)
        {
            int roleId = _shownRoleId;
            if (roleId == 0) return;

            bool withNested = false;
            int nested = levelChanged ? _view.NestedSections(right.Id) : 0;
            if (nested > 0)
            {
                DialogResult answer = MessageBox.Show(
                    $"Установить этот уровень и всем вложенным разделам ({nested})?\n\n"
                    + "Да — «" + right.Name + "» и все вложенные разделы.\nНет — только «" + right.Name + "».\n\n"
                    + "Действия (смена статусов и другие) разрешаются отдельно.",
                    "Права роли", MessageBoxButtons.YesNoCancel, MessageBoxIcon.Question);
                if (answer == DialogResult.Cancel)
                {
                    _view.ResetRight(right.Id);
                    return;
                }
                withNested = answer == DialogResult.Yes;
            }

            (RoleModel Role, List<RoleRightTreeModel> Rights) result = default;
            void Reset() { if (_shownRoleId == roleId) _view.ResetRight(right.Id); }
            if (!await RunAsync(async () => result = await _service.SetRightAsync(roleId, right, withNested),
                    "Ошибка редактирования", Reset))
                return;

            if (_shownRoleId == roleId) _view.UpdateRights(result.Rights);
            Store(result.Role);
        }

        #endregion

        /// <summary>Запрос к серверу под курсором ожидания. Ошибка показывается, когда курсор уже освобождён.</summary>
        /// <param name="onFail">Выполняется при ошибке до сообщения.</param>
        /// <returns>true — запрос выполнен.</returns>
        private async Task<bool> RunAsync(Func<Task> action, string errorCaption, Action? onFail = null)
        {
            string? error = null;
            await _queue.WaitAsync();
            try
            {
                using (Utils.Busy(_view)) await action();
            }
            catch (Exception ex)
            {
                error = ex.Message;
            }
            finally
            {
                _queue.Release();
            }

            if (IsClosed) return false;
            if (error == null) return true;
            onFail?.Invoke();
            MessageBox.Show(error, errorCaption, MessageBoxButtons.OK, MessageBoxIcon.Error);
            return false;
        }

        /// <summary>Форму закрыли, пока шёл запрос.</summary>
        private bool IsClosed => _view is Control { IsDisposed: true };
    }
}
