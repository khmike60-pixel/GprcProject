using GrpcCommonNet.Library.Common;
using GrpcWinForms.Controls.UserPermissionsUI.Models;
using System;
using System.Collections.Generic;

namespace GrpcWinForms.Controls.UserPermissionsUI.Views.Interfaces
{
    /// <summary> Режим, в котором будет работать форма ролей. </summary>
    public enum RolesManagerViewMode
    {
        /// <summary> Обычный режим. </summary>
        Default,
        /// <summary> Режим выбора роли. </summary>
        SelectRole
    }

    public interface IRolesManagerView
    {
        RolesManagerViewMode ViewMode { get; }

        event Action OnLoad;
        event Action OnAddRole;
        event Action OnRefreshRoles;
        event Action OnRefreshRights;
        event Action OnRoleSelChange;
        event Action<int> OnDuplicateRole;
        event Action<RoleModel> OnDeleteRole;
        /// <summary>Копия роли с новыми значениями.</summary>
        event Action<RoleModel> OnEditRole;
        /// <summary>Копия права с новыми значениями; true — изменён уровень, а не отметки.</summary>
        event Action<RoleRightTreeModel, bool> OnEditRight;

        /// <summary>Id текущей роли; роль не выбрана — 0.</summary>
        int CurrentRoleId { get; }

        void ShowRoles(IEnumerable<RoleModel> roles, int currentId);
        /// <summary>Новая роль встаёт перед текущей и становится текущей.</summary>
        void InsertRole(RoleModel role);
        /// <summary>Записывает роль в её строку, на месте.</summary>
        void UpdateRole(RoleModel role);
        void RemoveRole(int id);

        void SetLevels(IEnumerable<RightValueValue> levels);
        void ShowRights(IReadOnlyList<RoleRightTreeModel> rights);
        /// <summary>Записывает права в их узлы, на месте.</summary>
        void UpdateRights(IEnumerable<RoleRightTreeModel> rights);
        /// <summary>Возвращает в узел сохранённое значение (правка не удалась или отменена).</summary>
        void ResetRight(int id);
        /// <summary>Сколько разделов вложено в объект (действия не считаются).</summary>
        int NestedSections(int id);
    }
}
