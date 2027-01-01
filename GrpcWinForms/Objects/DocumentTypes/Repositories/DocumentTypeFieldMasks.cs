namespace GrpcWinForms.Objects.DocumentTypes.Repositories
{
    /// <summary>Наборы полей (FieldMask) для запросов типов документов.</summary>
    public static class DocumentTypeFieldMasks
    {
        /// <summary>Все поля — для справочника типов документов.</summary>
        public static readonly string[] Full =
        {
            "id", "parent", "ids", "parents", "name", "code", "form", "currency_type", "data",
            "country_currency_id", "view_master", "view_detail", "is_default", "approved", "checked", "kind_id", "is_contract",
            "base_type_id"
        };

        /// <summary>Минимум для построения дерева выбора.</summary>
        public static readonly string[] Tree = { "id", "parent", "name", "code", "form", "base_type_id" };
    }
}
