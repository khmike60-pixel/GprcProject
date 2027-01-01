using GrpcWinForms.Controls.UserPermissionsUI.Models;
using GrpcWinForms.Controls.UserPermissionsUI.Services.Implementaions;
using GrpcWinForms.Controls.UserPermissionsUI.Services.Interfaces;
using GrpcWinForms.Controls.UserPermissionsUI.Views.Interfaces;
using GrpcWinForms.Models;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading;
using System.Threading.Tasks;

namespace GrpcWinForms.Controls.UserPermissionsUI.Presenters
{
    public class RightObjectsManagerPresenter
    {
        private IRightObjectsManagerView _view;
        private IRightObjectsService _objectsRightService;

        public RightObjectsManagerPresenter(IRightObjectsManagerView view, IRightObjectsService objectsRightService)
        {
            _view = view;
            _view.OnLoad += View_OnLoad;
            _view.OnRefresh += View_Refresh;
            _view.OnAdd += View_OnAdd;
            _view.OnEdit += View_OnEdit;
            _view.OnDelete += View_OnDelete;
            _view.OnMove += View_OnMove;

            _objectsRightService = objectsRightService;
        }

        public void ShowView() =>
            _view.Show();

        private readonly SemaphoreSlim _queue = new(1, 1);      // запросы идут по одному, в порядке действий

        private async void View_OnLoad() => await LoadAsync(null);

        private async void View_Refresh(RightObjectTreeModel selectedModel) => await LoadAsync(selectedModel);

        private async Task LoadAsync(RightObjectTreeModel? selectedModel)
        {
            List<RightObjectTreeModel>? data = null;
            if (await RunAsync(async () => data = await _objectsRightService.GetAsync(), "Ошибка загрузки"))
                _view.Refresh(data!, selectedModel);
        }

        private async void View_OnAdd(int parentId)
        {
            RightObjectTreeModel? added = null;
            if (await RunAsync(async () => added = await _objectsRightService.AddAsync(parentId), "Ошибка добавления"))
                _view.AddNode(added!);
        }

        private async void View_OnEdit(RightObjectTreeModel model)
        {
            if (string.IsNullOrWhiteSpace(model.Name) || string.IsNullOrWhiteSpace(model.Code))
            {
                _view.ResetNode(model.Id);
                ShowError("Имя и код не могут быть пустыми", "Ошибка редактирования");
                return;
            }

            // Старые значения возвращаются до сообщения об ошибке
            if (await RunAsync(() => _objectsRightService.EditAsync(model), "Ошибка редактирования",
                    () => _view.ResetNode(model.Id)))
                _view.UpdateNode(model);
        }

        private async void View_OnDelete(RightObjectTreeModel model)
        {
            if (MessageBox.Show($"Удалить объект права «{model.Name}»?", "Подтвердить удаление",
                    MessageBoxButtons.OKCancel, MessageBoxIcon.Question) != DialogResult.OK)
                return;

            if (await RunAsync(() => _objectsRightService.DeleteAsync(model.Id), "Ошибка удаления"))
                _view.RemoveNode(model.Id);
        }

        private async void View_OnMove(RightObjectTreeModel model, RightObjectTreeModel? parentModel)
        {
            int parentId = parentModel?.Id ?? 0;
            if (await RunAsync(() => _objectsRightService.MoveAsync(model.Id, parentId), "Ошибка перемещения"))
                model.ParentId = parentId;
            else
                await LoadAsync(model);     // узел в гриде уже перенесён — показываем, как в базе
        }

        /// <summary>
        /// Запрос к серверу под курсором ожидания. Ошибка показывается, когда курсор уже освобождён.
        /// </summary>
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

            if (error == null) return !IsClosed;
            if (IsClosed) return false;
            onFail?.Invoke();
            ShowError(error, errorCaption);
            return false;
        }

        /// <summary>Форму закрыли, пока шёл запрос.</summary>
        private bool IsClosed => _view is Control { IsDisposed: true };

        private static void ShowError(string message, string caption) =>
            MessageBox.Show(message, caption, MessageBoxButtons.OK, MessageBoxIcon.Error);
    }
}
