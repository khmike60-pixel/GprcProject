using GrpcCommonNet.Library.Common;
using GrpcWinForms.Controls.UserPermissionsUI.Models;
using System.Collections.Generic;
using System.Threading.Tasks;

namespace GrpcWinForms.Controls.UserPermissionsUI.Services.Interfaces
{
    /// <summary>Роли и их права. Ошибка сервера приходит исключением с готовым текстом.</summary>
    public interface IRolesService
    {
        Task<List<RoleModel>> GetAsync();

        /// <summary>Новая роль с наименованием «Новая роль N».</summary>
        Task<RoleModel> AddAsync();

        /// <summary>Наименование, признак «по умолчанию» и отметки. Возвращает сохранённую роль.</summary>
        Task<RoleModel> EditAsync(RoleModel role);

        Task DeleteAsync(int roleId);

        /// <summary>Копия роли со всеми правами.</summary>
        Task<RoleModel> DuplicateAsync(int roleId);

        /// <summary>Уровни доступа и их наименования.</summary>
        Task<List<RightValueValue>> GetLevelsAsync();

        /// <summary>Все объекты прав со значениями роли.</summary>
        Task<List<RoleRightTreeModel>> GetRightsAsync(int roleId);

        /// <summary>Меняет право роли. Возвращает роль (отметки сняты) и права объекта с вложенными.</summary>
        /// <param name="withNested">Тот же уровень — всем вложенным разделам.</param>
        Task<(RoleModel Role, List<RoleRightTreeModel> Rights)> SetRightAsync(int roleId, RoleRightTreeModel right, bool withNested);
    }
}
