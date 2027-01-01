namespace GrpcWinForms.Controls.PermissionManager
{
    /// <summary>
    /// Коды глобальных прав (global_db): «Общие справочники» (кроме типов документов), «Пользователи и
    /// приложения» и «Глобальные права». Они общие с другими программами. В локальных правах таких кодов быть не должно.
    /// </summary>
    public static class GlobalRights
    {
        public const string Contragents = "Contragents";
        public const string OurCompanies = "Owners";
        public const string Banks = "Banks";
        public const string Departments = "Departments";
        public const string Products = "CatalogGoods";
        public const string Units = "Units";
        public const string Currencies = "Currencies";
        public const string CurrencyRates = "CurrencyRates";
        public const string SalePurchaseTypes = "CountryCurr";
        public const string SalePurchaseRates = "ApprovedRates";     // курсы используемых валют
        public const string Locations = "Cities";
        public const string Warehouses = "Places";

        // Формы самих глобальных прав
        public const string RightObjects = "RightObjects";
        public const string Roles = "Roles";
        public const string RightSubjects = "RightSubjects";

        // Объектов ещё нет в global_db: пока их не заведут, формы доступны всем
        public const string Employees = "Employees";
        public const string Users = "Users";
        public const string Applications = "Applications";
        public const string ApplicationUsers = "ApplicationUsers";
    }
}
