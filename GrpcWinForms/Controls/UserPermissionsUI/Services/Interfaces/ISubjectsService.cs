using GrpcCommonNet.Library.Common;
using GrpcWinForms.Controls.UserPermissionsUI.Models;
using System.Collections.Generic;
using System.Threading.Tasks;

namespace GrpcWinForms.Controls.UserPermissionsUI.Services.Interfaces
{
    /// <summary>Субъекты прав и их роли. Ошибка сервера приходит исключением с готовым текстом.</summary>
    public interface ISubjectsService
    {
        Task<List<SubjectModel>> GetAsync();

        /// <summary>Списки для формы субъекта.</summary>
        Task<(List<SubjectSourceModel> Users, List<SubjectSourceModel> Locations, List<SubjectSourceModel> OurCompanies)> GetSourcesAsync();

        /// <summary>Создаёт (Id = 0) или меняет субъект. Возвращает сохранённый.</summary>
        /// <param name="copyFromId">Новому — роли этого субъекта; 0 — роль по умолчанию.</param>
        Task<SubjectModel> SaveAsync(SubjectModel subject, int copyFromId = 0);

        /// <summary>Меняет склад и (или) организацию у нескольких субъектов — у всех или ни у одного. Возвращает изменённые.</summary>
        /// <param name="locationId">0 — любой склад; null — не менять.</param>
        /// <param name="ourCompanyId">0 — любая организация; null — не менять.</param>
        Task<List<SubjectModel>> SetScopeAsync(IEnumerable<int> ids, int? locationId, int? ourCompanyId);

        Task DeleteAsync(int id);

        /// <summary>Все роли с признаком, назначена ли роль субъекту.</summary>
        Task<List<SubjectRoleModel>> GetRolesAsync(int subjectId);

        /// <summary>Назначает или снимает роль. Возвращает субъект с новым перечнем ролей.</summary>
        Task<SubjectModel> SetRoleAsync(int subjectId, int roleId, bool assigned);

        /// <summary>Итоговые права по всем ролям субъекта.</summary>
        Task<List<RoleRightTreeModel>> GetRightsAsync(int subjectId);

        /// <summary>Уровни доступа и их наименования.</summary>
        Task<List<RightValueValue>> GetLevelsAsync();
    }
}
