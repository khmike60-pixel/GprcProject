namespace GrpcWinForms.Objects.Users.Repositories
{
    /// <summary>
    /// Наборы полей пользователя для запросов списка (FieldMask).
    /// </summary>
    public static class UserFieldMasks
    {
        /// <summary>Все поля, нужные для отображения и редактирования пользователя (без пароля).</summary>
        public static readonly string[] Full =
        {
            "id", "contragent_id", "user_login", "user_symbol", "user_is_blocked", "user_name", "contragent"
        };
    }
}
