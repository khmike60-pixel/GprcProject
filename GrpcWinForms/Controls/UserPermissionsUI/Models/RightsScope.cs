namespace GrpcWinForms.Controls.UserPermissionsUI.Models
{
    /// <summary>
    /// Набор прав, с которым работает форма. Формы у наборов общие; в глобальном субъект — только
    /// пользователь, без склада и своей организации.
    /// </summary>
    public sealed record RightsScope(string DbName, bool IsGlobal)
    {
        /// <summary>Права этого приложения.</summary>
        public static readonly RightsScope Local = new("hubtrade", false);

        /// <summary>Права, общие с другими программами.</summary>
        public static readonly RightsScope Global = new("global_db", true);

        /// <summary>«глобальные» или «локальные» — для заголовка формы.</summary>
        public string Title => IsGlobal ? "глобальные" : "локальные";
    }
}
