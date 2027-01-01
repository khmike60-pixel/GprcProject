using GrpcCommonNet.Library.Common;
using GrpcWinForms.Controls.UserPermissionsUI.Models;
using System;
using System.Collections.Generic;

namespace GrpcWinForms.Controls.UserPermissionsUI.Views.Interfaces
{
    public interface ISubjectsManagerView
    {
        event Action OnLoad;
        event Action OnAdd;
        /// <summary>Новый субъект с теми же ролями.</summary>
        event Action<SubjectModel> OnDuplicate;
        event Action<SubjectModel> OnEdit;
        event Action<SubjectModel> OnDelete;
        /// <summary>Массовое изменение: субъекты и новые склад и организация (0 — любые; null — не менять).</summary>
        event Action<IReadOnlyList<SubjectModel>, int?, int?> OnMassEdit;
        event Action OnRefresh;
        event Action OnRefreshRights;
        event Action OnSubjectSelChange;
        /// <summary>Роль и новый признак «назначена».</summary>
        event Action<int, bool> OnSetRole;

        /// <summary>Набор прав: в глобальном у субъекта нет склада и организации.</summary>
        RightsScope Scope { get; }

        /// <summary>Id текущего субъекта; не выбран — 0.</summary>
        int CurrentSubjectId { get; }

        void ShowSubjects(IEnumerable<SubjectModel> subjects, int currentId);
        /// <summary>Новый субъект встаёт перед текущим и становится текущим.</summary>
        void InsertSubject(SubjectModel subject);
        /// <summary>Записывает субъект в его строку, на месте.</summary>
        void UpdateSubject(SubjectModel subject);
        /// <summary>То же для нескольких; пометки сохраняются.</summary>
        void UpdateSubjects(IReadOnlyCollection<SubjectModel> subjects);
        void RemoveSubject(int id);

        void ShowRoles(IEnumerable<SubjectRoleModel> roles);
        /// <summary>Возвращает отметку роли (назначить или снять не удалось).</summary>
        void ResetRole(int roleId, bool assigned);

        void SetLevels(IEnumerable<RightValueValue> levels);
        void ShowRights(IReadOnlyList<RoleRightTreeModel> rights);
    }
}
