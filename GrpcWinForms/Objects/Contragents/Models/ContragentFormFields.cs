using Google.Protobuf.WellKnownTypes;
using GrpcCommonNet.Library.Common;

namespace GrpcWinForms.Objects.Contragents.Models
{
    /// <summary>
    /// Поля формы контрагента: имя в маске изменения (как в contragent.proto) и значение. На сервер
    /// отправляются только изменённые. Даты приходят и уходят временем UTC без сдвига: важен только день.
    /// </summary>
    public static class ContragentFormFields
    {
        public const string EntityDate = "entity.entity_date_actualized";
        public const string PersonDate = "person.person_date_actualized";

        private static readonly Dictionary<string, Func<Contragent, string?>> Fields = new()
        {
            ["name"] = c => c.Name,
            ["taxno"] = c => c.Taxno,
            ["country_id"] = c => c.CountryId > 0 ? c.CountryId.ToString() : null,
            ["prefix"] = c => c.Prefix,

            ["entity.entity_date_actualized"] = c => Day(c.Entity?.EntityDateActualized),
            ["entity.entity_vat_number"] = c => c.Entity?.EntityVatNumber,
            ["entity.entity_name"] = c => c.Entity?.EntityName,
            ["entity.entity_lat_name"] = c => c.Entity?.EntityLatName,
            ["entity.entity_address"] = c => c.Entity?.EntityAddress,
            ["entity.entity_lat_address"] = c => c.Entity?.EntityLatAddress,
            ["entity.entity_fact_address"] = c => c.Entity?.EntityFactAddress,
            ["entity.entity_phone"] = c => c.Entity?.EntityPhone,
            ["entity.entity_email"] = c => c.Entity?.EntityEmail,
            ["entity.enity_site"] = c => c.Entity?.EnitySite,
            ["entity.entity_contactor"] = c => c.Entity?.EntityContactor,
            ["entity.entity_contactor_phone"] = c => c.Entity?.EntityContactorPhone,
            ["entity.entity_contactor_position"] = c => c.Entity?.EntityContactorPosition,
            ["entity.enity_comment"] = c => c.Entity?.EnityComment,

            ["person.person_date_actualized"] = c => Day(c.Person?.PersonDateActualized),
            ["person.person_surname"] = c => c.Person?.PersonSurname,
            ["person.person_first_name"] = c => c.Person?.PersonFirstName,
            ["person.person_patronymic"] = c => c.Person?.PersonPatronymic,
            ["person.person_name"] = c => c.Person?.PersonName,
            ["person.person_lat_name"] = c => c.Person?.PersonLatName,
            ["person.person_inps"] = c => c.Person?.PersonInps,
            ["person.person_sex"] = c => c.Person != null && c.Person.HasPersonSex ? c.Person.PersonSex.ToString() : null,
            ["person.person_birth_date"] = c => Day(c.Person?.PersonBirthDate),
            ["person.person_passport_series"] = c => c.Person?.PersonPassportSeries,
            ["person.person_passport_number"] = c => c.Person?.PersonPassportNumber,
            ["person.person_passport_date_issue"] = c => Day(c.Person?.PersonPassportDateIssue),
            ["person.person_passport_date_expired"] = c => Day(c.Person?.PersonPassportDateExpired),
            ["person.person_passport_issued_by"] = c => c.Person?.PersonPassportIssuedBy,
            ["person.person_address_registration"] = c => c.Person?.PersonAddressRegistration,
            ["person.person_address_residence"] = c => c.Person?.PersonAddressResidence,
            ["person.person_phone"] = c => c.Person?.PersonPhone,
            ["person.person_email"] = c => c.Person?.PersonEmail,
            ["person.person_comment"] = c => c.Person?.PersonComment,
        };

        /// <summary>Имена полей, значения которых отличаются.</summary>
        public static List<string> Changed(Contragent before, Contragent after)
        {
            string other = after.Type == ContragentType.Entity ? "person." : "entity.";
            return Fields.Where(f => !f.Key.StartsWith(other) && Text(f.Value(before)) != Text(f.Value(after)))
                .Select(f => f.Key).ToList();
        }

        public static DateTime? ToDate(Timestamp? value) => value?.ToDateTime().Date;

        public static Timestamp? ToTimestamp(DateTime? value) =>
            value == null ? null : Timestamp.FromDateTime(DateTime.SpecifyKind(value.Value.Date, DateTimeKind.Utc));

        private static string Text(string? value) => (value ?? string.Empty).Trim();

        private static string? Day(Timestamp? value) => ToDate(value)?.ToString("yyyy-MM-dd");
    }
}
