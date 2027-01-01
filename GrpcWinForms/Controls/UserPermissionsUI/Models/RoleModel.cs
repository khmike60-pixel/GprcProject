using System;

namespace GrpcWinForms.Controls.UserPermissionsUI.Models
{
    /// <summary>Роль в списке.</summary>
    public class RoleModel
    {
        public int Id { get; set; }
        public string Name { get; set; } = string.Empty;
        public bool IsDefault { get; set; }
        public bool IsChecked { get; set; }
        public bool IsApproved { get; set; }
        public string CheckedBy { get; set; } = string.Empty;
        public string ApprovedBy { get; set; } = string.Empty;

        /// <summary>Колонка «Статус»: утверждена, проверена или пусто.</summary>
        public string Status => IsApproved ? "✔" : IsChecked ? "➕" : string.Empty;

        public RoleModel Copy() => (RoleModel)MemberwiseClone();
    }
}
