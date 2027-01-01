using Google.Protobuf.WellKnownTypes;
using GrpcCommonNet.Library.Common;
using System.Text.Json;

namespace GrpcCommonNet.Service.Repository;

/// <summary>
/// Поля контрагента, которые можно записать: путь в маске (имена как в contragent.proto) — имя поля в
/// p_data процедур Contragent_Create / Contragent_Update и его значение.
/// </summary>
internal static class ContragentFields
{
    private sealed record Field(string Key, Func<Contragent, string?> Value);

    private static readonly Dictionary<string, Field> Map = new()
    {
        ["name"] = new("name", c => c.Name),
        ["taxno"] = new("taxno", c => c.Taxno),          // ИНН юрлица, ПИНФЛ физлица
        ["country_id"] = new("country_id", c => Id(c.CountryId)),
        ["prefix"] = new("prefix", c => c.Prefix),

        ["entity.entity_date_actualized"] = new("date_beg", c => Date(c.Entity?.EntityDateActualized)),
        ["entity.entity_geocountry_id_rsd"] = new("country_rsd_id", c => Id(c.Entity?.EntityGeocountryIdRsd)),
        ["entity.entity_vat_number"] = new("vat_number", c => c.Entity?.EntityVatNumber),
        ["entity.entity_name"] = new("full_name", c => c.Entity?.EntityName),
        ["entity.entity_short"] = new("short", c => c.Entity?.EntityShort),
        ["entity.entity_lat_name"] = new("lat_name", c => c.Entity?.EntityLatName),
        ["entity.entity_address"] = new("address", c => c.Entity?.EntityAddress),
        ["entity.entity_lat_address"] = new("lat_address", c => c.Entity?.EntityLatAddress),
        ["entity.entity_fact_address"] = new("fact_address", c => c.Entity?.EntityFactAddress),
        ["entity.entity_phone"] = new("phone", c => c.Entity?.EntityPhone),
        ["entity.entity_fact_phone"] = new("fact_phone", c => c.Entity?.EntityFactPhone),
        ["entity.entity_email"] = new("email", c => c.Entity?.EntityEmail),
        ["entity.enity_site"] = new("site", c => c.Entity?.EnitySite),
        ["entity.entity_contactor"] = new("contactor", c => c.Entity?.EntityContactor),
        ["entity.entity_contactor_phone"] = new("contactor_phone", c => c.Entity?.EntityContactorPhone),
        ["entity.entity_contactor_position"] = new("contactor_position", c => c.Entity?.EntityContactorPosition),
        ["entity.enity_comment"] = new("comment", c => c.Entity?.EnityComment),
        ["entity.entity_date_open"] = new("date_open", c => Date(c.Entity?.EntityDateOpen)),
        ["entity.entity_date_closed"] = new("date_closed", c => Date(c.Entity?.EntityDateClosed)),
        ["entity.entity_tax_inspect"] = new("tax_inspect", c => c.Entity?.EntityTaxInspect),
        ["entity.entity_deal"] = new("deal", c => c.Entity?.EntityDeal),
        ["entity.entity_zip"] = new("zip", c => c.Entity?.EntityZip),
        ["entity.entity_okonh"] = new("okonh", c => c.Entity?.EntityOkonh),
        ["entity.enity_okpo"] = new("okpo", c => c.Entity?.EnityOkpo),
        ["entity.entity_kopf"] = new("kopf", c => c.Entity?.EntityKopf),
        ["entity.entity_kfs"] = new("kfs", c => c.Entity?.EntityKfs),
        ["entity.entity_soogu"] = new("soogu", c => c.Entity?.EntitySoogu),
        ["entity.entity_soato"] = new("soato", c => c.Entity?.EntitySoato),
        ["entity.entity_kpp"] = new("kpp", c => c.Entity?.EntityKpp),
        ["entity.entity_oked"] = new("oked", c => c.Entity?.EntityOked),
        ["entity.entity_ogrn"] = new("ogrn", c => c.Entity?.EntityOgrn),

        ["person.person_date_actualized"] = new("date_beg", c => Date(c.Person?.PersonDateActualized)),
        ["person.person_geocountry_id_rsd"] = new("country_rsd_id", c => Id(c.Person?.PersonGeocountryIdRsd)),
        ["person.person_surname"] = new("surname", c => c.Person?.PersonSurname),
        ["person.person_first_name"] = new("first_name", c => c.Person?.PersonFirstName),
        ["person.person_patronymic"] = new("patronymic", c => c.Person?.PersonPatronymic),
        ["person.person_name"] = new("full_name", c => c.Person?.PersonName),
        ["person.person_lat_name"] = new("lat_name", c => c.Person?.PersonLatName),
        ["person.person_short"] = new("short", c => c.Person?.PersonShort),
        ["person.person_inps"] = new("inps", c => c.Person?.PersonInps),
        ["person.person_sex"] = new("sex", c => c.Person != null && c.Person.HasPersonSex ? c.Person.PersonSex.ToString() : null),
        ["person.person_birth_date"] = new("birth_date", c => Date(c.Person?.PersonBirthDate)),
        ["person.person_birth_place"] = new("birth_place", c => c.Person?.PersonBirthPlace),
        ["person.person_nationality"] = new("nationality", c => c.Person?.PersonNationality),
        ["person.person_passport_series"] = new("passport_series", c => c.Person?.PersonPassportSeries),
        ["person.person_passport_number"] = new("passport_number", c => c.Person?.PersonPassportNumber),
        ["person.person_passport_date_issue"] = new("passport_date", c => Date(c.Person?.PersonPassportDateIssue)),
        ["person.person_passport_issued_by"] = new("passport_issued_by", c => c.Person?.PersonPassportIssuedBy),
        ["person.person_passport_date_expired"] = new("passport_end", c => Date(c.Person?.PersonPassportDateExpired)),
        ["person.person_address_residence"] = new("address_residence", c => c.Person?.PersonAddressResidence),
        ["person.person_address_registration"] = new("address_registration", c => c.Person?.PersonAddressRegistration),
        ["person.person_phone"] = new("phone", c => c.Person?.PersonPhone),
        ["person.person_email"] = new("email", c => c.Person?.PersonEmail),
        ["person.person_comment"] = new("comment", c => c.Person?.PersonComment),
    };

    /// <summary>Все поля контрагента этого типа.</summary>
    public static IEnumerable<string> PathsOf(ContragentType type)
    {
        string other = type == ContragentType.Entity ? "person." : "entity.";
        return Map.Keys.Where(p => !p.StartsWith(other));
    }

    /// <summary>p_data для процедур: только указанные поля; пустое значение — пустая строка (очистить поле).</summary>
    public static string ToJson(Contragent contragent, IEnumerable<string> paths)
    {
        var data = new Dictionary<string, string>();
        foreach (string path in paths)
        {
            if (!Map.TryGetValue(path, out Field? field))
                throw new ArgumentException("Это поле контрагента нельзя изменить: " + path);
            data[field.Key] = field.Value(contragent)?.Trim() ?? string.Empty;
        }
        return JsonSerializer.Serialize(data);
    }

    private static string? Id(long? id) => id > 0 ? id.ToString() : null;

    // Даты приходят временем UTC без сдвига, как их отдаёт чтение
    private static string? Date(Timestamp? value) => value?.ToDateTime().ToString("yyyy-MM-dd");
}
