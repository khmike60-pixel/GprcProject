using GrpcWinForms.Controls.UserPermissionsUI.Models;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace GrpcWinForms.Controls.UserPermissionsUI.Services.Interfaces
{
    /// <summary>
    /// Объекты прав. Все вызовы асинхронные: ждать их через .Result или GetResult() в потоке формы нельзя —
    /// форма зависнет. Ошибка сервера приходит исключением с готовым текстом.
    /// </summary>
    public interface IRightObjectsService
    {
        /// <summary> Возвращает список объектов прав. </summary>
        Task<List<RightObjectTreeModel>> GetAsync();

        /// <summary> Добавляет новый объект права с именем и кодом по умолчанию. </summary>
        Task<RightObjectTreeModel> AddAsync(int parentId);

        /// <summary> Сохраняет имя, код и признак проверки / утверждения. </summary>
        Task EditAsync(RightObjectTreeModel model);

        /// <summary> Удаляет объект. Объект с потомками или с правами у ролей сервер не удалит. </summary>
        Task DeleteAsync(int id);

        /// <summary> Переносит объект вместе с потомками. </summary>
        /// <param name="id">Переносимый объект.</param>
        /// <param name="parentId">Новый родитель; 0 — корень.</param>
        Task MoveAsync(int id, int parentId);
    }
}
