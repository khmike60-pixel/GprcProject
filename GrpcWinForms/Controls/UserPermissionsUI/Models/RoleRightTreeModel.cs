using SmartLib;

namespace GrpcWinForms.Controls.UserPermissionsUI.Models
{
    /// <summary>Объект права со значением у выбранной роли.</summary>
    public class RoleRightTreeModel : ITreeData
    {
        public int Id { get; set; }
        public int ParentId { get; set; }
        public string Name { get; set; } = string.Empty;
        /// <summary>Уровень: PermissionValue (0–3); у действия — 0 (нет) или 3 (разрешено).</summary>
        public int Value { get; set; }
        public bool CheckValue { get; set; }
        public bool ApproveValue { get; set; }
        public bool CheckAndApproveEnable { get; set; }
        /// <summary>Действие (смена статуса и т. п.), а не раздел с уровнем доступа.</summary>
        public bool IsAction { get; set; }

        public RoleRightTreeModel Copy() => (RoleRightTreeModel)MemberwiseClone();
    }
}
