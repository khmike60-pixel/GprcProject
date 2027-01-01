namespace GrpcWinForms.Controls.UserPermissionsUI.Models
{
    /// <summary>Субъект локальных прав: пользователь + склад + своя организация.</summary>
    public class SubjectModel
    {
        public int Id { get; set; }
        public int UserId { get; set; }
        /// <summary>Фамилия и инициалы; нет физлица — имя входа.</summary>
        public string UserName { get; set; } = string.Empty;
        public string Login { get; set; } = string.Empty;
        public bool IsBlocked { get; set; }
        /// <summary>Склад, город, регион или страна; 0 — любой склад.</summary>
        public int LocationId { get; set; }
        public string LocationName { get; set; } = string.Empty;
        /// <summary>Своя организация; 0 — любая.</summary>
        public int OurCompanyId { get; set; }
        public string OurCompanyName { get; set; } = string.Empty;
        /// <summary>Права не проверяются в пределах склада и организации субъекта.</summary>
        public bool IsAdmin { get; set; }
        public string RoleNames { get; set; } = string.Empty;

        // Колонки грида
        public string Location => LocationId == 0 ? "любой" : LocationName;
        public string OurCompany => OurCompanyId == 0 ? "любая" : OurCompanyName;
    }

    /// <summary>Роль и назначена ли она субъекту.</summary>
    public class SubjectRoleModel
    {
        public int Id { get; set; }
        public string Name { get; set; } = string.Empty;
        public bool IsAssigned { get; set; }
    }

    /// <summary>Элемент списка выбора: пользователь, место или организация.</summary>
    public class SubjectSourceModel
    {
        public int Id { get; set; }
        public string Name { get; set; } = string.Empty;
        public string Note { get; set; } = string.Empty;
    }
}
