namespace GrpcWinForms.Objects.Users.Repositories
{
    /// <summary>
    /// Условия отбора пользователей. Пустые значения означают «без фильтра».
    /// </summary>
    public class UsersFilter
    {
        public string Login { get; init; } = string.Empty;

        public string ApplicationName { get; init; } = string.Empty;

        public int ContragentId { get; init; }

        /// <summary>null — все, false — только активные, true — только блокированные.</summary>
        public bool? IsBlocked { get; init; }
    }
}
