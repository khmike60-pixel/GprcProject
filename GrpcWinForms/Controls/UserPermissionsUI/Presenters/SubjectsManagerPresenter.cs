using GrpcCommonNet.Library.Common;
using GrpcWinForms.Controls.UserPermissionsUI.Models;
using GrpcWinForms.Controls.UserPermissionsUI.Services.Interfaces;
using GrpcWinForms.Controls.UserPermissionsUI.Views.Forms;
using GrpcWinForms.Controls.UserPermissionsUI.Views.Interfaces;
using GrpcWinForms.Models;
using System;
using System.Collections.Generic;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace GrpcWinForms.Controls.UserPermissionsUI.Presenters
{
    /// <summary>Форма «Субъекты прав»: слева субъекты, справа роли текущего субъекта и его итоговые права.</summary>
    public class SubjectsManagerPresenter
    {
        private readonly ISubjectsManagerView _view;
        private readonly ISubjectsService _service;
        private readonly SemaphoreSlim _queue = new(1, 1);          // запросы идут по одному, в порядке действий

        private int _shownId;           // чьи роли и права показаны; 0 — ничьи
        private int _requestedId;       // чьи запрошены последними

        public SubjectsManagerPresenter(ISubjectsManagerView view, ISubjectsService service)
        {
            _view = view;
            _service = service;

            _view.OnLoad += View_OnLoad;
            _view.OnAdd += () => Create(null);
            _view.OnDuplicate += Create;
            _view.OnEdit += View_OnEdit;
            _view.OnDelete += View_OnDelete;
            _view.OnMassEdit += View_OnMassEdit;
            _view.OnRefresh += async () => await LoadAsync();
            _view.OnRefreshRights += async () => await ShowDetailsAsync(reload: true);
            _view.OnSubjectSelChange += async () => await ShowDetailsAsync();
            _view.OnSetRole += View_OnSetRole;
        }

        private async void View_OnLoad()
        {
            List<RightValueValue>? levels = null;
            if (!await RunAsync(async () => levels = await _service.GetLevelsAsync(), "Ошибка загрузки")) return;
            _view.SetLevels(levels!);
            await LoadAsync();
        }

        private async Task LoadAsync()
        {
            int currentId = _view.CurrentSubjectId;
            List<SubjectModel>? subjects = null;
            if (!await RunAsync(async () => subjects = await _service.GetAsync(), "Ошибка загрузки")) return;
            _view.ShowSubjects(subjects!, currentId);
            await ShowDetailsAsync(reload: true);
        }

        /// <summary>Новый субъект; source — образец: те же значения и роли, меняют склад, организацию или пользователя.</summary>
        private void Create(SubjectModel? source)
        {
            using var form = new SubjectForm(_service, _view.Scope, null, source);
            if (form.ShowDialog(_view as IWin32Window) == DialogResult.OK) _view.InsertSubject(form.Saved!);
        }

        private async void View_OnEdit(SubjectModel subject)
        {
            using (var form = new SubjectForm(_service, _view.Scope, subject, null))
            {
                if (form.ShowDialog(_view as IWin32Window) != DialogResult.OK) return;
                _view.UpdateSubject(form.Saved!);
            }
            await ShowDetailsAsync(reload: true);       // признак администратора меняет итоговые права
        }

        /// <summary>Склад или организация помеченным субъектам (подтверждение уже спросил грид).</summary>
        private async void View_OnMassEdit(IReadOnlyList<SubjectModel> subjects, int? locationId, int? ourCompanyId)
        {
            // Субъекты, где значение уже стоит, не записываем
            List<int> ids = subjects
                .Where(s => (locationId ?? s.LocationId) != s.LocationId || (ourCompanyId ?? s.OurCompanyId) != s.OurCompanyId)
                .Select(s => s.Id).ToList();
            if (ids.Count == 0) return;

            List<SubjectModel>? saved = null;
            if (await RunAsync(async () => saved = await _service.SetScopeAsync(ids, locationId, ourCompanyId), "Ошибка массового изменения"))
                _view.UpdateSubjects(saved!);
        }

        private async void View_OnDelete(SubjectModel subject)
        {
            string scope = _view.Scope.IsGlobal
                ? "Права пропадут и в других программах, которые используют глобальные права."
                : $"Склад: {subject.Location}\nСвоя организация: {subject.OurCompany}";
            if (MessageBox.Show($"Удалить субъект и назначенные ему роли?\n\n{subject.UserName}\n{scope}\n\n"
                    + "Сам пользователь останется.", "Подтвердить удаление",
                    MessageBoxButtons.OKCancel, MessageBoxIcon.Question) != DialogResult.OK)
                return;

            if (!await RunAsync(() => _service.DeleteAsync(subject.Id), "Ошибка удаления")) return;
            _view.RemoveSubject(subject.Id);
            await ShowDetailsAsync();
        }

        private async void View_OnSetRole(int roleId, bool assigned)
        {
            int subjectId = _shownId;
            if (subjectId == 0) return;

            SubjectModel? saved = null;
            List<RoleRightTreeModel>? rights = null;
            void Reset() { if (_shownId == subjectId) _view.ResetRole(roleId, !assigned); }
            if (!await RunAsync(async () => saved = await _service.SetRoleAsync(subjectId, roleId, assigned), "Ошибка назначения роли", Reset))
                return;

            _view.UpdateSubject(saved!);
            if (await RunAsync(async () => rights = await _service.GetRightsAsync(subjectId), "Ошибка загрузки прав")
                && _shownId == subjectId)
                _view.ShowRights(rights!);
        }

        /// <summary>
        /// Роли и итоговые права текущего субъекта. Пока шёл запрос, могли выбрать другого — тогда ответ не
        /// показывается.
        /// </summary>
        private async Task ShowDetailsAsync(bool reload = false)
        {
            int id = _view.CurrentSubjectId;
            if (!reload && id == _requestedId) return;
            _requestedId = id;

            var roles = new List<SubjectRoleModel>();
            var rights = new List<RoleRightTreeModel>();
            if (id > 0)
            {
                bool loaded = await RunAsync(async () =>
                {
                    roles = await _service.GetRolesAsync(id);
                    rights = await _service.GetRightsAsync(id);
                }, "Ошибка загрузки ролей и прав");

                if (IsClosed || _requestedId != id) return;
                if (!loaded)
                {
                    _requestedId = 0;           // повторный выбор субъекта запросит снова
                    id = 0;
                    roles = new List<SubjectRoleModel>();
                    rights = new List<RoleRightTreeModel>();
                }
            }

            _shownId = id;
            _view.ShowRoles(roles);
            _view.ShowRights(rights);
        }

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
