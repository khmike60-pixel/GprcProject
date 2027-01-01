using Google.Protobuf.WellKnownTypes;
using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.Contragent;
using GrpcCommonNet.Service.Models;
using GrpcCommonNet.Service.Repository;
using Microsoft.Extensions.Hosting;
using MySql.Data.MySqlClient;
using System;
using System.Data;
using System.Data.Common;
using System.Drawing.Printing;
using static System.Net.Mime.MediaTypeNames;

public class ContragentRepository
{
    private readonly string _connectionString = "";
    private readonly ILogger<ContragentRepository> _logger;
/*    private readonly string sqlFields = @"
            s.ID_M_SUBJ , -- subject 0
            s.TYPE_SUBJ , -- subject 1
            s.TIN_SUBJ , -- subject 2
            s.TINEXT_SUBJ , -- subject 3
            s.MCODE_SUBJ , -- subject 4
            s.IS_COUNTER_SUBJ , -- subject 5            старый
            s.OldRfrId , -- subject 6                   старый
            s.ID_M_COUNTRY , -- subject 7               старый
            s.VISIBLE_IN_ANY_COUNTRY , -- subject 8     ???
            s.OldRfrOrgId , -- subject 9                старый
            s.IsCustom , -- subject 10                  старый
            s.IsExporter , -- subject 11                старый
            s.IsVendor , -- subject 12                  старый
            s.OldRfrId2 , -- subject 13                 старый
            s.OldOrgIds , -- subject 14                 старый
            s.OldPeopleIds , -- subject 15              старый
            s.OldOrgId1 , -- subject 16                 старый
            s.OldOrgId2 , -- subject 17                 старый
            s.OldOrgId3 , -- subject 18                 старый
            s.OldPeoplId1 , -- subject 19               старый
            s.OldPeoplId2 , -- subject 20               старый
            s.OldPeoplId3 , -- subject 21               старый
            s.RWSOrgId , -- subject 22
            s.RegNum , -- subject 23
            s.MicrosCode , -- subject 24
            s.MicrosCodeConfirm , -- subject 25
            s.CorrectINN , -- subject 26
            s.PIN_SUBJ , -- subject 27
            s.DisplayRegNumb , -- subject 28
            s.SPCShortName , -- subject 29
            s.SPCFullName , -- subject 30
            s.Status , -- subject 31
            s.Prefix , -- subject 32
            s.WhoSetStatus , -- subject 33
            s.WhenSetStatus , -- subject 34
            s.ID_M_GEOCOUNTRY , -- subject 35
            c.Country_Code2, -- country 36

            e.ID_M_ENT , -- entity 37
            e.ID_M_SUBJ , -- entity 38
            e.ID_M_COUNTRY_RSD , -- entity 39
            e.ID_M_COUNTRY , -- entity 40
            e.ID_M_GEO , -- entity 41
            e.DATE_BEG , -- entity 42
            e.NameOrg , -- entity 43
            e.Short , -- entity 44
            e.Address , -- entity 45
            e.Fax , -- entity 46
            e.EMail , -- entity 47
            e.Phone , -- entity 48
            e.OKONH , -- entity 49
            e.OKPO , -- entity 50
            e.Comment , -- entity 51
            e.Site , -- entity 52
            e.Prefix , -- entity 53
            e.IsActive , -- entity 54
            e.DClose , -- entity 55
            e.DOpen , -- entity 56
            e.KOPF , -- entity 57
            e.KFS , -- entity 58
            e.SOOGU , -- entity 58
            e.SOATO , -- entity 60
            e.TaxInspect , -- entity 61
            e.Deal , -- entity 62
            e.ZIP , -- entity 63
            e.ContName , -- entity 64
            e.ContPhone , -- entity 65
            e.ContPost , -- entity 66
            e.LatName , -- entity 67
            e.LatAddr , -- entity 68
            e.INNControl , -- entity 69
            e.FAddress , -- entity 70
            e.FPhone , -- entity 71
            e.IsCustom , -- entity 72
            e.KPP , -- entity 73
            e.OGRN , -- entity 74
            e.IsExporter , -- entity 75
            e.CurrencyKind , -- entity 76
            e.OKED , -- entity 77
            e.IsVendor , -- entity 78
            e.NDSRegNum , -- entity 79
            e.ID_M_GEOLOCATIONS , -- entity 80
            e.ID_M_GEOCOUNTRY , -- entity 81
            e.ID_M_GEOCOUNTRY_RSD , -- entity 82

            p.ID_M_PERSON , -- person 83
            p.ID_M_SUBJ , -- person 84
            p.DATE_BEG , -- person 85
            p.ID_M_COUNTRY , -- person 86
            p.ID_M_COUNTRY_RSD , -- person 87
            p.Name , -- person 88
            p.NameLatin , -- person 89
            p.Surname , -- person 90
            p.Firstname , -- person 91
            p.Patronymic , -- person 92
            p.Short , -- person 93
            p.BirthDay , -- person 94
            p.BirthPlace , -- person 95
            p.PassportSer , -- person 96
            p.PassportNumb , -- person 97
            p.PassportDate , -- person 98
            p.PassportHand , -- person 99
            p.PassportEnd , -- person 100
            p.Address , -- person 101
            p.ADDRESS_PASP_PERS , -- person 102
            p.ADDRESS_TMP_PERS , -- person 103
            p.Phone , -- person 104
            p.EMail , -- person 105
            p.Nation , -- person 106
            p.Sex , -- person 107
            p.Education , -- person 108
            p.EducCenter , -- person 109
            p.EducEnd , -- person 110
            p.EducKind , -- person 111
            p.DiplomSpec , -- person 112
            p.DiplomQual , -- person 113
            p.DiplomNumber , -- person 114
            p.DiplomDate , -- person 115
            p.DiplomFillDate , -- person 116
            p.MainSpec , -- person 117
            p.SpecServRecord , -- person 118
            p.AllServRecord , -- person 119
            p.LastWorkPlace , -- person 120
            p.WorkPhone , -- person 121
            p.DischDate , -- person 122
            p.FamilyState , -- person 123
            p.Child , -- person 124
            p.MilitaryGroup , -- person 125
            p.MilitaryCat , -- person 126
            p.MilitaryStruct , -- person 127
            p.MilitaryRecNumb , -- person 128
            p.MilitarySpec , -- person 129
            p.MilitaryRepair , -- person 130
            p.MilitaryDepart , -- person 131
            p.Rem , -- person 132
            p.AcadDegree , -- person 133
            p.AcadRank , -- person 134
            p.DATE_TMP_FROM_PERS , -- person 135
            p.DATE_TMP_TO_PERS , -- person 136
            p.ID_NATION , -- person 137
            p.DATE_OPEN_PCOMP , -- person 138
            p.DATE_CLOSE_PCOMP , -- person 139
            p.NUMB_GUV_PCOMP , -- person 140
            p.INPS , -- person 141
            p.PINFL , -- person 142
            p.ID_M_GEOCOUNTRY , -- person 143
            p.ID_M_GEOCOUNTRY_RSD  -- person 144";
-- Test
*/

    private readonly string sqlFrom = @"
        from global_db.m_subject s
            left join global_db.locations c on c.location_id = s.ID_M_GEOCOUNTRY 
        LEFT JOIN global_db.m_entity e ON e.ID_M_ENT =
            (SELECT e2.ID_M_ENT
                FROM global_db.m_entity e2
                WHERE e2.ID_M_SUBJ = s.ID_M_SUBJ
                ORDER BY e2.DATE_BEG DESC
                LIMIT 1
            )
        LEFT JOIN global_db.m_person p ON p.ID_M_PERSON =
            (SELECT p2.ID_M_PERSON
                FROM global_db.m_person p2
                WHERE p2.ID_M_SUBJ = s.ID_M_SUBJ
                ORDER BY p2.DATE_BEG DESC
                LIMIT 1
            ) 
        ";

    private readonly string with = @"
        WITH 
            Entity AS (
                SELECT 
                    e1.*,
                    ROW_NUMBER() OVER (PARTITION BY e1.ID_M_SUBJ ORDER BY e1.DATE_BEG DESC) as rn
                FROM global_db.m_entity e1
                WHERE e1.DATE_BEG <= @target_date
            ),
            Person AS (
                SELECT 
                    p1.*,
                    ROW_NUMBER() OVER (PARTITION BY p1.ID_M_SUBJ ORDER BY p1.DATE_BEG DESC) as rn
                FROM global_db.m_person p1
                WHERE p1.DATE_BEG <= @target_date
            )
        ";

    public ContragentRepository(ILogger<ContragentRepository> logger, IConfiguration configuration)
    {
        _logger = logger;
        _connectionString = configuration.GetConnectionString("MySql");
    }

    #region Методы получения данных контрагента

    public async Task<Contragent> GetByIdAsync(long id, UserData userData)
    {
        try
        {
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();
            using var cmd = conn.CreateCommand();

            cmd.CommandText = with + @"
                    SELECT 
                        s.*,
                        e.*,
                        p.*,
                        e.NameOrg as EntityName,
                        e.DATE_BEG as EntityActualDate,
                        p.Name as PersonName,
                        p.DATE_BEG as PersonActualDate,
	                    s.TIN_SUBJ,
	                    s.PIN_SUBJ,
                        CASE WHEN JSON_TYPE(JSON_EXTRACT(c.location_data, '$.Code2')) = 'STRING' THEN JSON_UNQUOTE(JSON_EXTRACT(c.location_data, '$.Code2')) END AS Country_Code2
                    FROM global_db.m_subject s
                        LEFT JOIN Entity e ON e.ID_M_SUBJ = s.ID_M_SUBJ AND e.rn = 1 AND s.TYPE_SUBJ = 0
                        LEFT JOIN Person p ON p.ID_M_SUBJ = s.ID_M_SUBJ AND p.rn = 1 AND s.TYPE_SUBJ = 1
                        LEFT JOIN global_db.locations c ON c.location_id = s.ID_M_GEOCOUNTRY
                ";

            cmd.CommandText += $@"
                                where 1 = 1
                                and s.ID_M_SUBJ = {id};";
            cmd.Parameters.AddWithValue("@target_date", DateTime.Now);

            using var rdr = await cmd.ExecuteReaderAsync();
            Dictionary<string, int>? personColumns = null;
            Contragent contragent = new Contragent();
            if (await rdr.ReadAsync())
            {
                contragent = new Contragent();
                contragent = ContragentFill(rdr);

                switch (contragent.Type)
                {
                    case ContragentType.Entity:
                        contragent.Entity = new Entity();
                        contragent.Entity = EntityFill(rdr);
                        break;
                    case ContragentType.Person:
                        contragent.Person = new Person();
                        contragent.Person = PersonFill(rdr, personColumns ??= PersonColumns(rdr));
                        break;
                }
            }
            return contragent;
        }
        catch (Exception ex)
        {
            throw new Exception("Ошибка в GetListAsync:", ex);
        }
    }

    public async Task<List<Contragent>> ListAsync(
        string contragentName,
        string contragentTaxno,
        ContragentTypeFilter contragentTypeFilter,
        string countrySymbol,
        int? pageNumber, int? pageSize,
        UserData userData)
    {
        try
        {
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();
            using var cmd = conn.CreateCommand();

            string _contragentFilter = string.Empty;
            switch (contragentTypeFilter)
            {
                case ContragentTypeFilter.EntityFilter:
                    _contragentFilter = "0";
                    break;
                case ContragentTypeFilter.PersonFilter:
                    _contragentFilter = "1";
                    break;
                case ContragentTypeFilter.UnknownFilter:
                    _contragentFilter = "2,3";
                    break;
                case ContragentTypeFilter.All:
                default:
                    _contragentFilter = "0,1,2,3";
                    break;
            }

            cmd.CommandText = with + @"
                    SELECT 
                        s.*,
                        e.*,
                        p.*,
                        e.NameOrg as EntityName,
                        e.DATE_BEG as EntityActualDate,
                        p.Name as PersonName,
                        p.DATE_BEG as PersonActualDate,
	                    s.TIN_SUBJ,
	                    s.PIN_SUBJ,
                        CASE WHEN JSON_TYPE(JSON_EXTRACT(c.location_data, '$.Code2')) = 'STRING' THEN JSON_UNQUOTE(JSON_EXTRACT(c.location_data, '$.Code2')) END AS Country_Code2
                    FROM global_db.m_subject s
                        LEFT JOIN Entity e ON e.ID_M_SUBJ = s.ID_M_SUBJ AND e.rn = 1 AND s.TYPE_SUBJ = 0
                        LEFT JOIN Person p ON p.ID_M_SUBJ = s.ID_M_SUBJ AND p.rn = 1 AND s.TYPE_SUBJ = 1
                        LEFT JOIN global_db.locations c ON c.location_id = s.ID_M_GEOCOUNTRY
                ";
            cmd.CommandText += $@"
                                WHERE 1 = 1
                                    AND (@contragentName is null or @contragentName = '' or s.MCODE_SUBJ LIKE CONCAT('%',@contragentName,'%'))
                                    AND (@contragentTaxno is null or @contragentTaxno = '' or s.TIN_SUBJ LIKE CONCAT('%',@contragentTaxno,'%') OR s.PIN_SUBJ LIKE CONCAT('%',@contragentTaxno,'%'))
                                    AND (s.TYPE_SUBJ in ({_contragentFilter}))
                                    AND (@countrySymbol is null or @countrySymbol = '' or CASE WHEN JSON_TYPE(JSON_EXTRACT(c.location_data, '$.Code2')) = 'STRING' THEN JSON_UNQUOTE(JSON_EXTRACT(c.location_data, '$.Code2')) END LIKE CONCAT('%',@countrySymbol,'%')) ";

            cmd.Parameters.AddWithValue("@contragentName", contragentName);
            cmd.Parameters.AddWithValue("@contragentTaxno", contragentTaxno);
            cmd.Parameters.AddWithValue("@countrySymbol", countrySymbol);
            cmd.Parameters.AddWithValue("@target_date", DateTime.Now);
            if (pageNumber != null && pageNumber > 0)
            {
                cmd.CommandText += " LIMIT @offset, @pageSize";
                cmd.Parameters.AddWithValue("@offset", (pageNumber - 1) * pageSize);
                cmd.Parameters.AddWithValue("@pageSize", pageSize);
            }
            using var rdr = await cmd.ExecuteReaderAsync();
            Dictionary<string, int>? personColumns = null;
            List<Contragent> contragents = new List<Contragent>();

            while (await rdr.ReadAsync())
            {
                Contragent contragent = new Contragent();
                contragent = ContragentFill(rdr);

                switch (contragent.Type)
                {
                    case ContragentType.Person:
                        contragent.Person = new Person();
                        contragent.Person = PersonFill(rdr, personColumns ??= PersonColumns(rdr));
                        break;
                    case ContragentType.Entity:
                        contragent.Entity = new Entity();
                        contragent.Entity = EntityFill(rdr);
                        break;
                }
                contragents.Add(contragent);
            }
            return contragents;
        }
        catch (Exception ex)
        {
            throw new Exception("Ошибка в GetListAsync: " + ex.Message);
        }
    }

    public async Task<List<Contragent>> ShortListAsync( string contragentName, string contragentTaxno,
        ContragentTypeFilter contragentTypeFilter, string countrySymbol, bool prefixNotEmpty, string prefix, int? pageNumber, int? pageSize,
        UserData userData)
    {
        try
        {
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();
            using var cmd = conn.CreateCommand();

            string _contragentFilter = string.Empty;
            switch (contragentTypeFilter)
            {
                case ContragentTypeFilter.EntityFilter:
                    _contragentFilter = "0";
                    break;
                case ContragentTypeFilter.PersonFilter:
                    _contragentFilter = "1";
                    break;
                case ContragentTypeFilter.UnknownFilter:
                    _contragentFilter = "2,3";
                    break;
                case ContragentTypeFilter.All:
                default:
                    _contragentFilter = "0,1,2,3";
                    break;
            }

            cmd.CommandText = with + @"
                    SELECT 
                        s.*,
--                        e.*,
--                        p.*,
                        e.NameOrg as EntityName,
                        e.DATE_BEG as EntityActualDate,
                        p.Name as PersonName,
                        p.DATE_BEG as PersonActualDate,
	                    s.TIN_SUBJ,
	                    s.PIN_SUBJ,
                        CASE WHEN JSON_TYPE(JSON_EXTRACT(c.location_data, '$.Code2')) = 'STRING' THEN JSON_UNQUOTE(JSON_EXTRACT(c.location_data, '$.Code2')) END AS Country_Code2
                    FROM global_db.m_subject s
                        LEFT JOIN Entity e ON e.ID_M_SUBJ = s.ID_M_SUBJ AND e.rn = 1 AND s.TYPE_SUBJ = 0
                        LEFT JOIN Person p ON p.ID_M_SUBJ = s.ID_M_SUBJ AND p.rn = 1 AND s.TYPE_SUBJ = 1
                        LEFT JOIN global_db.locations c ON c.location_id = s.ID_M_GEOCOUNTRY
                ";
            cmd.CommandText += $@"
                                WHERE 1 = 1
                                    AND (@contragentName is null or @contragentName = '' or s.MCODE_SUBJ LIKE CONCAT('%',@contragentName,'%'))
                                    AND (@contragentTaxno is null or @contragentTaxno = '' or s.TIN_SUBJ LIKE CONCAT('%',@contragentTaxno,'%') OR s.PIN_SUBJ LIKE CONCAT('%',@contragentTaxno,'%'))
                                    AND (s.TYPE_SUBJ in ({_contragentFilter}))
                                    AND (@countrySymbol is null or @countrySymbol = '' or CASE WHEN JSON_TYPE(JSON_EXTRACT(c.location_data, '$.Code2')) = 'STRING' THEN JSON_UNQUOTE(JSON_EXTRACT(c.location_data, '$.Code2')) END LIKE CONCAT('%',@countrySymbol,'%')) 
                                    AND (@prefixNotEmpty = 0 or (s.Prefix is not null and s.Prefix <> '')) 
                                    AND (ifnull(@prefix,'') = '' or s.Prefix like CONCAT('%',@prefix,'%'))"
                                    ;

            cmd.CommandText += $@"
                                ORDER BY s.MCODE_SUBJ ";

            cmd.Parameters.AddWithValue("@contragentName", contragentName);
            cmd.Parameters.AddWithValue("@contragentTaxno", contragentTaxno);
            cmd.Parameters.AddWithValue("@countrySymbol", countrySymbol);
            cmd.Parameters.AddWithValue("@target_date", DateTime.Now);
            cmd.Parameters.AddWithValue("@prefixNotEmpty", prefixNotEmpty);
            cmd.Parameters.AddWithValue("@prefix", prefix);
            if (pageNumber != null && pageNumber > 0)
            {
                cmd.CommandText += " LIMIT @offset, @pageSize";
                cmd.Parameters.AddWithValue("@offset", (pageNumber - 1) * pageSize);
                cmd.Parameters.AddWithValue("@pageSize", pageSize);
            }
            using var rdr = await cmd.ExecuteReaderAsync();
            Dictionary<string, int>? personColumns = null;
            List<Contragent> contragents = new List<Contragent>();

            while (await rdr.ReadAsync())
            {
                Contragent contragent = new Contragent();
                contragent = ContragentFill(rdr);

                //switch (contragent.Type)
                //{
                //    case ContragentType.Person:
                //        contragent.Person = new Person();
                //        contragent.Person = PersonFill(rdr, personColumns ??= PersonColumns(rdr));
                //        break;
                //    case ContragentType.Entity:
                //        contragent.Entity = new Entity();
                //        contragent.Entity = EntityFill(rdr);
                //        break;
                //}
                contragents.Add(contragent);
            }
            return contragents;
        }
        catch (Exception ex)
        {
            throw new Exception("Ошибка в GetListAsync: " + ex.Message);
        }
    }

    public List<Contragent> SearchList(string searchText, int? pageNumber, int? pageSize, 
        UserData userData)
    {
        try
        {
            using var conn = new MySqlConnection(_connectionString);
            conn.Open();
            using var cmd = conn.CreateCommand();

            string _contragentFilter = string.Empty;

            cmd.CommandText = @"
                    SELECT 
                        s.ID_M_SUBJ Id,
                        s.MCODE_SUBJ Name,
                        IF(s.TYPE_SUBJ = 0, s.TIN_SUBJ, IF(s.TYPE_SUBJ = 1, s.PIN_SUBJ, '')) as TaxNo
                    FROM global_db.m_subject s ";
            cmd.CommandText += $@"
                    WHERE 1 = 1
                        AND (
                            s.MCODE_SUBJ LIKE CONCAT('%',@contragentName,'%')
                            OR
                            s.TIN_SUBJ LIKE CONCAT('%',@contragentTaxno,'%') 
                            OR 
                            s.PIN_SUBJ LIKE CONCAT('%',@contragentTaxno,'%')
                        ) ";

            cmd.CommandText += $@"
                                ORDER BY s.MCODE_SUBJ ";

            cmd.Parameters.AddWithValue("@contragentName", searchText);
            cmd.Parameters.AddWithValue("@contragentTaxno", searchText);
            if (pageNumber != null && pageNumber > 0)
            {
                cmd.CommandText += " LIMIT @offset, @pageSize";
                cmd.Parameters.AddWithValue("@offset", (pageNumber - 1) * pageSize);
                cmd.Parameters.AddWithValue("@pageSize", pageSize);
            }
            using var rdr = cmd.ExecuteReader();
            List<Contragent> contragents = new List<Contragent>();

            while (rdr.Read())
            {
                Contragent contragent = ContragentSearchFill(rdr);
                contragents.Add(contragent);
            }
            return contragents;
        }
        catch (Exception ex)
        {
            throw new Exception("Ошибка в SearchList: " + ex.Message);
        }
    }


    public async Task<long> CountAllAsync(
        string contragentName,
        string contragentTaxno,
        ContragentTypeFilter contragentTypeFilter,
        string countrySymbol,
        UserData userData)
    {
        try
        {
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();
            using var cmd = conn.CreateCommand();

            string _contragentFilter = string.Empty;
            switch (contragentTypeFilter)
            {
                case ContragentTypeFilter.EntityFilter:
                    _contragentFilter = "0";
                    break;
                case ContragentTypeFilter.PersonFilter:
                    _contragentFilter = "1";
                    break;
                case ContragentTypeFilter.UnknownFilter:
                    _contragentFilter = "2,3";
                    break;
                case ContragentTypeFilter.All:
                default:
                    _contragentFilter = "0,1,2,3";
                    break;
            }

            cmd.CommandText = with + @"
                    SELECT 
                        COUNT(*)
                    FROM global_db.m_subject s
                        LEFT JOIN Entity e ON e.ID_M_SUBJ = s.ID_M_SUBJ AND e.rn = 1 AND s.TYPE_SUBJ = 0
                        LEFT JOIN Person p ON p.ID_M_SUBJ = s.ID_M_SUBJ AND p.rn = 1 AND s.TYPE_SUBJ = 1
                        LEFT JOIN global_db.locations c ON c.location_id = s.ID_M_GEOCOUNTRY
                ";
            cmd.CommandText += $@"
                                WHERE 1 = 1
                                    AND (@contragentName is null or @contragentName = '' or s.MCODE_SUBJ LIKE CONCAT('%',@contragentName,'%'))
                                    AND (@contragentTaxno is null or @contragentTaxno = '' or s.TIN_SUBJ LIKE CONCAT('%',@contragentTaxno,'%') OR s.PIN_SUBJ LIKE CONCAT('%',@contragentTaxno,'%'))
                                    AND (s.TYPE_SUBJ in ({_contragentFilter}))
                                    AND (@countrySymbol is null or @countrySymbol = '' or CASE WHEN JSON_TYPE(JSON_EXTRACT(c.location_data, '$.Code2')) = 'STRING' THEN JSON_UNQUOTE(JSON_EXTRACT(c.location_data, '$.Code2')) END LIKE CONCAT('%',@countrySymbol,'%')) ";

            cmd.Parameters.AddWithValue("@contragentName", contragentName);
            cmd.Parameters.AddWithValue("@contragentTaxno", contragentTaxno);
            cmd.Parameters.AddWithValue("@countrySymbol", countrySymbol);
            cmd.Parameters.AddWithValue("@target_date", DateTime.Now);

            var count = await cmd.ExecuteScalarAsync();
            return Convert.ToInt64(count);
        }
        catch (Exception ex)
        {
            throw new Exception("Ошибка в CountAllAsync: " + ex.Message);
        }
    }

    /// <summary>
    /// Создание контрагента — юрлица или физлица (global_db.Contragent_Create). Пишутся все заполненные
    /// поля из ContragentFields. Возвращает контрагента, перечитанного из БД.
    /// </summary>
    public async Task<Contragent> CreateAsync(Contragent contragent, UserData userData)
    {
        if (contragent == null) throw new ArgumentException("Не указан контрагент");
        if (contragent.Type != ContragentType.Entity && contragent.Type != ContragentType.Person)
            throw new ArgumentException("Создавать можно только юрлица и физлица");

        string data = ContragentFields.ToJson(contragent, ContragentFields.PathsOf(contragent.Type));
        int id = 0;
        await InTransactionAsync(async (conn, tx) =>
        {
            using var cmd = new MySqlCommand("global_db.Contragent_Create", conn, tx) { CommandType = CommandType.StoredProcedure };
            cmd.Parameters.AddWithValue("p_type", (int)contragent.Type);
            cmd.Parameters.AddWithValue("p_data", data);
            cmd.Parameters.Add(new MySqlParameter("p_id", MySqlDbType.Int32) { Direction = ParameterDirection.Output });
            await cmd.ExecuteNonQueryAsync();
            id = Convert.ToInt32(cmd.Parameters["p_id"].Value);
        });
        return await GetByIdAsync(id, userData);
    }

    /// <summary>
    /// Изменение контрагента по маске (global_db.Contragent_Update); маска обязательна, имена полей —
    /// в ContragentFields. Тип не меняется. Правится текущая запись данных; если передана другая дата
    /// «Данные действуют с» — создаётся новая. Возвращает контрагента, перечитанного из БД.
    /// </summary>
    public async Task<Contragent> UpdateAsync(Contragent contragent, IEnumerable<string>? mask, UserData userData)
    {
        if (contragent == null || contragent.Id <= 0) throw new ArgumentException("Не указан контрагент");
        List<string> paths = (mask ?? Enumerable.Empty<string>())
            .Select(p => p.Trim().ToLowerInvariant()).Where(p => p != "").Distinct().ToList();
        if (paths.Count == 0) throw new ArgumentException("Не указаны изменяемые поля контрагента");

        string data = ContragentFields.ToJson(contragent, paths);
        await InTransactionAsync(async (conn, tx) =>
        {
            // Поля юрлица не должны попасть в физлицо и наоборот: имена полей в процедуре общие
            using (var check = new MySqlCommand("SELECT TYPE_SUBJ FROM global_db.m_subject WHERE ID_M_SUBJ = @id", conn, tx))
            {
                check.Parameters.AddWithValue("@id", contragent.Id);
                object? type = await check.ExecuteScalarAsync();
                if (type != null && type != DBNull.Value)
                {
                    string other = Convert.ToInt32(type) == 0 ? "person." : "entity.";
                    if (paths.Any(p => p.StartsWith(other)))
                        throw new ArgumentException("Переданные поля не подходят типу контрагента");
                }
            }
            using var cmd = new MySqlCommand("global_db.Contragent_Update", conn, tx) { CommandType = CommandType.StoredProcedure };
            cmd.Parameters.AddWithValue("p_id", contragent.Id);
            cmd.Parameters.AddWithValue("p_data", data);
            await cmd.ExecuteNonQueryAsync();
        });
        return await GetByIdAsync(contragent.Id, userData);
    }

    /// <summary>
    /// Удаление контрагента (global_db.Contragent_Delete). Используемый не удаляется: ошибка с перечнем,
    /// где он используется.
    /// </summary>
    public async Task<bool> DeleteAsync(long contragentId, UserData userData)
    {
        await InTransactionAsync(async (conn, tx) =>
        {
            using var cmd = new MySqlCommand("global_db.Contragent_Delete", conn, tx) { CommandType = CommandType.StoredProcedure };
            cmd.Parameters.AddWithValue("p_id", contragentId);
            await cmd.ExecuteNonQueryAsync();
        });
        return true;
    }

    /// <summary>Удаление списка: каждый контрагент отдельно. Возвращает не удалённых с причиной.</summary>
    public async Task<List<UndeletedItem>> DeleteIdsAsync(List<int> list, UserData userData)
    {
        var undeleted = new List<UndeletedItem>();
        foreach (int id in list.Where(i => i > 0).Distinct())
        {
            try
            {
                await DeleteAsync(id, userData);
            }
            catch (MySqlException ex)
            {
                _logger.LogWarning(ex, "Контрагент {Id} не удалён", id);
                undeleted.Add(new UndeletedItem { Id = id, Reason = ex.Message });
            }
        }
        return undeleted;
    }

    private async Task InTransactionAsync(Func<MySqlConnection, MySqlTransaction, Task> action)
    {
        using var conn = new MySqlConnection(_connectionString);
        await conn.OpenAsync();
        using var tx = await conn.BeginTransactionAsync();
        try
        {
            await action(conn, tx);
            await tx.CommitAsync();
        }
        catch
        {
            await tx.RollbackAsync();
            throw;
        }
    }

    #endregion

    #region Методы работы со своими организациями

    public async Task<Contragent> GetOurCompanyAsync(int id, UserData userData)
    {
        try
        {
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();
            using var cmd = conn.CreateCommand();

            cmd.CommandText = with + @"
                    SELECT 
                        s.*,
                        e.*,
                        p.*,
                        e.NameOrg as EntityName,
                        e.DATE_BEG as EntityActualDate,
                        p.Name as PersonName,
                        p.DATE_BEG as PersonActualDate,
	                    s.TIN_SUBJ,
	                    s.PIN_SUBJ,
                        CASE WHEN JSON_TYPE(JSON_EXTRACT(c.location_data, '$.Code2')) = 'STRING' THEN JSON_UNQUOTE(JSON_EXTRACT(c.location_data, '$.Code2')) END AS Country_Code2
                    FROM global_db.m_subject s
                        LEFT JOIN Entity e ON e.ID_M_SUBJ = s.ID_M_SUBJ AND e.rn = 1 AND s.TYPE_SUBJ = 0
                        LEFT JOIN Person p ON p.ID_M_SUBJ = s.ID_M_SUBJ AND p.rn = 1 AND s.TYPE_SUBJ = 1
                        LEFT JOIN global_db.locations c ON c.location_id = s.ID_M_GEOCOUNTRY
                        RIGHT JOIN refers.m_oursubject oc ON oc.ID_M_SUBJ = s.ID_M_SUBJ
                ";

            cmd.CommandText += $@"
                                where 1 = 1
                                and oc.ID_M_SUBJ = {id};";
            cmd.Parameters.AddWithValue("@target_date", DateTime.Now);

            using var rdr = await cmd.ExecuteReaderAsync();
            Dictionary<string, int>? personColumns = null;
            Contragent contragent = new Contragent();
            if (await rdr.ReadAsync())
            {
                contragent = new Contragent();
                contragent = ContragentFill(rdr);

                switch (contragent.Type)
                {
                    case ContragentType.Entity:
                        contragent.Entity = new Entity();
                        contragent.Entity = EntityFill(rdr);
                        break;
                    case ContragentType.Person:
                        contragent.Person = new Person();
                        contragent.Person = PersonFill(rdr, personColumns ??= PersonColumns(rdr));
                        break;
                }
            }
            return contragent;
        }
        catch (Exception ex)
        {
            throw new Exception("Ошибка в GeOurCompanyAsync:", ex);
        }
    }

    public async Task<List<Contragent>> ListOurCompanyAsync(
        string contragentName,
        string contragentTaxno,
        ContragentTypeFilter contragentTypeFilter,
        string countrySymbol,
        int? pageNumber, int? pageSize,
        UserData userData)
    {
        try
        {
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();
            using var cmd = conn.CreateCommand();

            string _contragentFilter = string.Empty;
            switch (contragentTypeFilter)
            {
                case ContragentTypeFilter.EntityFilter:
                    _contragentFilter = "0";
                    break;
                case ContragentTypeFilter.PersonFilter:
                    _contragentFilter = "1";
                    break;
                case ContragentTypeFilter.UnknownFilter:
                    _contragentFilter = "2,3";
                    break;
                case ContragentTypeFilter.All:
                default:
                    _contragentFilter = "0,1,2,3";
                    break;
            }

            cmd.CommandText = with + @"
                    SELECT 
                        s.*,
                        e.*,
                        p.*,
                        e.NameOrg as EntityName,
                        e.DATE_BEG as EntityActualDate,
                        p.Name as PersonName,
                        p.DATE_BEG as PersonActualDate,
                        s.TIN_SUBJ,
                        s.PIN_SUBJ,
                        CASE WHEN JSON_TYPE(JSON_EXTRACT(c.location_data, '$.Code2')) = 'STRING' THEN JSON_UNQUOTE(JSON_EXTRACT(c.location_data, '$.Code2')) END AS Country_Code2
                    FROM global_db.m_subject s
                        LEFT JOIN Entity e ON e.ID_M_SUBJ = s.ID_M_SUBJ AND e.rn = 1 AND s.TYPE_SUBJ = 0
                        LEFT JOIN Person p ON p.ID_M_SUBJ = s.ID_M_SUBJ AND p.rn = 1 AND s.TYPE_SUBJ = 1
                        LEFT JOIN global_db.locations c ON c.location_id = s.ID_M_GEOCOUNTRY
                        RIGHT JOIN refers.m_oursubject oc ON oc.ID_M_SUBJ = s.ID_M_SUBJ
                ";

            cmd.CommandText += $@"
                                WHERE 1 = 1
                                    AND (@contragentName is null or @contragentName = '' or s.MCODE_SUBJ LIKE CONCAT('%',@contragentName,'%'))
                                    AND (@contragentTaxno is null or @contragentTaxno = '' or s.TIN_SUBJ LIKE CONCAT('%',@contragentTaxno,'%') OR s.PIN_SUBJ LIKE CONCAT('%',@contragentTaxno,'%'))
                                    AND (s.TYPE_SUBJ in ({_contragentFilter}))
                                    AND (@countrySymbol is null or @countrySymbol = '' or CASE WHEN JSON_TYPE(JSON_EXTRACT(c.location_data, '$.Code2')) = 'STRING' THEN JSON_UNQUOTE(JSON_EXTRACT(c.location_data, '$.Code2')) END LIKE CONCAT('%',@countrySymbol,'%')) ";

            cmd.CommandText += $@"
                                ORDER BY s.MCODE_SUBJ ";

            cmd.Parameters.AddWithValue("@contragentName", contragentName);
            cmd.Parameters.AddWithValue("@contragentTaxno", contragentTaxno);
            cmd.Parameters.AddWithValue("@countrySymbol", countrySymbol);
            cmd.Parameters.AddWithValue("@target_date", DateTime.Now);
            if (pageNumber != null && pageNumber > 0)
            {
                cmd.CommandText += " LIMIT @offset, @pageSize";
                cmd.Parameters.AddWithValue("@offset", (pageNumber - 1) * pageSize);
                cmd.Parameters.AddWithValue("@pageSize", pageSize);
            }
            
            
            using var rdr = await cmd.ExecuteReaderAsync();
            Dictionary<string, int>? personColumns = null;
            List<Contragent> contragents = new List<Contragent>();

            while (await rdr.ReadAsync())
            {
                Contragent contragent = new Contragent();
                contragent = ContragentFill(rdr);

                //switch (contragent.Type)
                //{
                //    case ContragentType.Person:
                //        contragent.Person = new Person();
                //        contragent.Person = PersonFill(rdr, personColumns ??= PersonColumns(rdr));
                //        break;
                //    case ContragentType.Entity:
                //        contragent.Entity = new Entity();
                //        contragent.Entity = EntityFill(rdr);
                //        break;
                //}
                contragents.Add(contragent);
            }
            return contragents;
        }
        catch (Exception ex)
        {
            throw new Exception("Ошибка в ListOurCompanyAsync:", ex);
        }
    }

    #endregion

    #region Внутренние методы
    private Entity EntityFill(System.Data.Common.DbDataReader rdr)
    {
        Entity entity = new Entity();

        entity.EntityId = rdr["ID_M_ENT"] == DBNull.Value  ? 0 : Convert.ToInt32(rdr["ID_M_ENT"]);
        entity.EntityDateActualized = rdr["DATE_BEG"] == DBNull.Value ? null : Timestamp.FromDateTime(Convert.ToDateTime(rdr["DATE_BEG"]).ToLocalTime().ToUniversalTime());
        entity.EntityPrefix = rdr["Prefix"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["Prefix"]);
        entity.EntityVatNumber = rdr["NDSRegNum"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["NDSRegNum"]);
        entity.EntityTaxInspect = rdr["TaxInspect"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["TaxInspect"]);
        entity.EntityTaxnoControl = rdr["INNControl"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["INNControl"]);
        entity.EntityCurrencyKind = rdr["CurrencyKind"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["CurrencyKind"]);

        entity.EnityComment = rdr["Comment"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["Comment"]);

        entity.EntityName = rdr["NameOrg"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["NameOrg"]);
        entity.EntityShort = rdr["Short"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["Short"]);
        entity.EntityAddress = rdr["Address"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["Address"]);
        entity.EntityPhone = rdr["Phone"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["Phone"]);
        entity.EntityEmail = rdr["EMail"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["EMail"]);
        entity.EnitySite = rdr["Site"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["Site"]);
        entity.EntityZip = rdr["ZIP"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["ZIP"]);
        //entity.EntityFax = rdr["Fax"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["Fax"]);
        entity.EntityLatName = rdr["LatName"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["LatName"]);
        entity.EntityLatAddress = rdr["LatAddr"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["LatAddr"]);
        entity.EntityFactAddress = rdr["FAddress"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["FAddress"]);
        entity.EntityFactPhone = rdr["FPhone"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["FPhone"]);

        entity.EntityContactor = rdr["ContName"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["ContName"]);
        entity.EntityContactorPhone = rdr["ContPhone"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["ContPhone"]);
        entity.EntityContactorPosition = rdr["ContPost"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["ContPost"]);

        entity.EntitySoato = rdr["SOATO"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["SOATO"]);
        entity.EntityOkonh = rdr["OKONH"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["OKONH"]);
        entity.EntityOgrn = rdr["OGRN"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["OGRN"]);
        entity.EntityKpp = rdr["KPP"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["KPP"]);
        entity.EnityOkpo = rdr["OKPO"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["OKPO"]);
        entity.EntityKopf = rdr["KOPF"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["KOPF"]);
        entity.EntitySoogu = rdr["SOOGU"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["SOOGU"]);
        entity.EntityOked = rdr["OKED"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["OKED"]);
        entity.EntityKfs = rdr["KFS"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["KFS"]);

        //entity.EnityIsExporter = rdr["IsExporter"] == DBNull.Value ? false : Convert.ToBoolean(rdr["IsExporter"]);
        entity.EntityIsCustom = rdr["IsCustom"] == DBNull.Value ? false : Convert.ToBoolean(rdr["IsCustom"]);
        //entity.EntityIsVendor = rdr["IsVendor"] == DBNull.Value ? false : Convert.ToBoolean(rdr["IsVendor"]);
        entity.EntityDeal = rdr["Deal"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["Deal"]);

        entity.EntityDateOpen = rdr["DOpen"] == DBNull.Value ? null : Timestamp.FromDateTime(Convert.ToDateTime(rdr["DOpen"]).ToLocalTime().ToUniversalTime());
        entity.EntityDateClosed = rdr["DClose"] == DBNull.Value ? null : Timestamp.FromDateTime(Convert.ToDateTime(rdr["DClose"]).ToLocalTime().ToUniversalTime());
        entity.EntityIsActive = rdr["IsActive"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["IsActive"]);

        entity.EntityGeocountryId = rdr["ID_M_GEOCOUNTRY"] == DBNull.Value ? 0 : Convert.ToInt64(rdr["ID_M_GEOCOUNTRY"]);
        entity.EntityGeocountryIdRsd = rdr["ID_M_GEOCOUNTRY_RSD"] == DBNull.Value ? 0 : Convert.ToInt64(rdr["ID_M_GEOCOUNTRY_RSD"]);
        entity.EntityLocationId = rdr["ID_M_GEO"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["ID_M_GEO"]);

        return entity;
    }

    /// <summary>
    /// Колонки физлица (p.*) по именам. В запросах перед ними стоят колонки m_subject и m_entity, и часть
    /// имён совпадает (Address, Phone, EMail, Short, DATE_BEG...): по одному имени читалась бы чужая колонка.
    /// </summary>
    private static Dictionary<string, int> PersonColumns(DbDataReader rdr)
    {
        var columns = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase);
        for (int i = rdr.GetOrdinal("ID_M_PERSON"); i < rdr.FieldCount; i++)
            columns.TryAdd(rdr.GetName(i), i);
        return columns;
    }

    private Person PersonFill(DbDataReader rdr, Dictionary<string, int> col)
    {
        Person person = new Person();
        person.PersonId = rdr[col["ID_M_PERSON"]] == DBNull.Value ? 0 : Convert.ToInt32(rdr[col["ID_M_PERSON"]]);
        person.PersonDateActualized = rdr[col["DATE_BEG"]] == DBNull.Value ? null : Timestamp.FromDateTime(Convert.ToDateTime(rdr[col["DATE_BEG"]]).ToLocalTime().ToUniversalTime());
        person.PersonTaxno = rdr[col["PINFL"]] == DBNull.Value ? string.Empty : Convert.ToString(rdr[col["PINFL"]]);
        person.PersonInps = rdr[col["INPS"]] == DBNull.Value ? string.Empty : Convert.ToString(rdr[col["INPS"]]);

        if (rdr[col["Sex"]] != DBNull.Value) person.PersonSex = Convert.ToInt32(rdr[col["Sex"]]);
        person.PersonName = rdr[col["Name"]] == DBNull.Value ? string.Empty : Convert.ToString(rdr[col["Name"]]);
        person.PersonFirstName = rdr[col["Firstname"]] == DBNull.Value ? string.Empty : Convert.ToString(rdr[col["Firstname"]]);
        person.PersonSurname = rdr[col["Surname"]] == DBNull.Value ? string.Empty : Convert.ToString(rdr[col["Surname"]]);
        person.PersonPatronymic = rdr[col["Patronymic"]] == DBNull.Value ? string.Empty : Convert.ToString(rdr[col["Patronymic"]]);
        person.PersonLatName = rdr[col["NameLatin"]] == DBNull.Value ? string.Empty : Convert.ToString(rdr[col["NameLatin"]]);
        person.PersonShort = rdr[col["Short"]] == DBNull.Value ? string.Empty : Convert.ToString(rdr[col["Short"]]);
        person.PersonBirthDate = rdr[col["BirthDay"]] == DBNull.Value ? null : Timestamp.FromDateTime(Convert.ToDateTime(rdr[col["BirthDay"]]).ToLocalTime().ToUniversalTime());
        person.PersonBirthPlace = rdr[col["BirthPlace"]] == DBNull.Value ? string.Empty : Convert.ToString(rdr[col["BirthPlace"]]);
        person.PersonFamilyState = rdr[col["FamilyState"]] == DBNull.Value ? 0 : Convert.ToInt32(rdr[col["FamilyState"]]);

        person.PersonPassportNumber = rdr[col["PassportNumb"]] == DBNull.Value ? string.Empty : Convert.ToString(rdr[col["PassportNumb"]]);
        person.PersonPassportSeries = rdr[col["PassportSer"]] == DBNull.Value ? string.Empty : Convert.ToString(rdr[col["PassportSer"]]);
        person.PersonPassportDateIssue = rdr[col["PassportDate"]] == DBNull.Value ? null : Timestamp.FromDateTime(Convert.ToDateTime(rdr[col["PassportDate"]]).ToLocalTime().ToUniversalTime());
        person.PersonPassportIssuedBy = rdr[col["PassportHand"]] == DBNull.Value ? string.Empty : Convert.ToString(rdr[col["PassportHand"]]);
        person.PersonPassportDateExpired = rdr[col["PassportEnd"]] == DBNull.Value ? null : Timestamp.FromDateTime(Convert.ToDateTime(rdr[col["PassportEnd"]]).ToLocalTime().ToUniversalTime());

        person.PersonAddressRegistration = rdr[col["ADDRESS_PASP_PERS"]] == DBNull.Value ? string.Empty : Convert.ToString(rdr[col["ADDRESS_PASP_PERS"]]);
        person.PersonAddressResidence = rdr[col["Address"]] == DBNull.Value ? string.Empty : Convert.ToString(rdr[col["Address"]]);

        person.PersonPhone = rdr[col["Phone"]] == DBNull.Value ? string.Empty : Convert.ToString(rdr[col["Phone"]]);
        person.PersonEmail = rdr[col["EMail"]] == DBNull.Value ? string.Empty : Convert.ToString(rdr[col["EMail"]]);
        person.PersonNationality = rdr[col["Nation"]] == DBNull.Value ? string.Empty : Convert.ToString(rdr[col["Nation"]]);

        person.PersonEducation = rdr[col["Education"]] == DBNull.Value ? 0 : Convert.ToInt32(rdr[col["Education"]]);
        person.PersonEducationInstitution = rdr[col["EducCenter"]] == DBNull.Value ? string.Empty : Convert.ToString(rdr[col["EducCenter"]]);
        person.PersonEducationEndDate = rdr[col["EducEnd"]] == DBNull.Value ? null : Timestamp.FromDateTime(Convert.ToDateTime(rdr[col["EducEnd"]]).ToLocalTime().ToUniversalTime());
        person.PersonEducationKind = rdr[col["EducKind"]] == DBNull.Value ? 0 : Convert.ToInt32(rdr[col["EducKind"]]);
        person.PersonDiplomNumber = rdr[col["DiplomNumber"]] == DBNull.Value ? string.Empty : Convert.ToString(rdr[col["DiplomNumber"]]);
        person.PersonDiplomDateIssue = rdr[col["DiplomDate"]] == DBNull.Value ? null : Timestamp.FromDateTime(Convert.ToDateTime(rdr[col["DiplomDate"]]).ToLocalTime().ToUniversalTime());
        person.PersonDiplomaSpeciality = rdr[col["DiplomSpec"]] == DBNull.Value ? string.Empty : Convert.ToString(rdr[col["DiplomSpec"]]);
        person.PersonDiplomaQualification = rdr[col["DiplomQual"]] == DBNull.Value ? string.Empty : Convert.ToString(rdr[col["DiplomQual"]]);
        person.PersonMainProfession = rdr[col["MainSpec"]] == DBNull.Value ? string.Empty : Convert.ToString(rdr[col["MainSpec"]]);
        person.PersonLastWorkPlace = rdr[col["LastWorkPlace"]] == DBNull.Value ? string.Empty : Convert.ToString(rdr[col["LastWorkPlace"]]);
        person.PersonDischDate = rdr[col["DischDate"]] == DBNull.Value ? null : Timestamp.FromDateTime(Convert.ToDateTime(rdr[col["DischDate"]]).ToLocalTime().ToUniversalTime());

        person.PersonGeocuntryId = rdr[col["ID_M_GEOCOUNTRY"]] == DBNull.Value ? 0 : Convert.ToInt32(rdr[col["ID_M_GEOCOUNTRY"]]);
        person.PersonGeocountryIdRsd = rdr[col["ID_M_GEOCOUNTRY_RSD"]] == DBNull.Value ? 0 : Convert.ToInt32(rdr[col["ID_M_GEOCOUNTRY_RSD"]]);

        person.PersonComment = rdr[col["Rem"]] == DBNull.Value ? string.Empty : Convert.ToString(rdr[col["Rem"]]);

        return person;  
    }

    private Contragent ContragentFill(DbDataReader rdr)
    {
        Contragent contragent = new Contragent();
        contragent.Id = rdr["ID_M_SUBJ"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["ID_M_SUBJ"]);
        contragent.Name = rdr["MCODE_SUBJ"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["MCODE_SUBJ"]);
        int type = rdr["TYPE_SUBJ"] == DBNull.Value ? 2 : Convert.ToInt32(rdr["TYPE_SUBJ"]);
        switch (type)
        {
            case 0:
                contragent.Type = ContragentType.Entity;
                contragent.Taxno = rdr["TIN_SUBJ"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["TIN_SUBJ"]);
                break;
            case 1:
                contragent.Type = ContragentType.Person;
                contragent.Taxno = rdr["PIN_SUBJ"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["PIN_SUBJ"]);
                break;
            default:
                contragent.Type = ContragentType.Unknown;
                break;
        }
        contragent.Prefix = rdr["Prefix"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["Prefix"]);
        contragent.CountrySymbol = rdr["Country_Code2"] == DBNull.Value ? string.Empty : Convert.ToString(rdr["Country_Code2"]);
        contragent.CountryId = rdr["ID_M_GEOCOUNTRY"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["ID_M_GEOCOUNTRY"]);

        // s.RWSOrgId , -- subject 22
        // s.RegNum , -- subject 23
        // s.MicrosCode , -- subject 24
        // s.MicrosCodeConfirm , -- subject 25
        // s.SPCShortName , -- subject 29
        // s.SPCFullName , -- subject 30
        // s.Status , -- subject 31
        // s.WhoSetStatus , -- subject 33
        // s.WhenSetStatus , -- subject 34

        return contragent;
    }

    private Contragent ContragentSearchFill(DbDataReader rdr)
    {
        Contragent contragent = new Contragent();
        contragent.Id   = rdr["Id"]     == DBNull.Value ? 0 : Convert.ToInt32(rdr["Id"]);
        contragent.Name = rdr["Name"]   == DBNull.Value ? string.Empty : Convert.ToString(rdr["Name"]);
        contragent.Taxno= rdr["TaxNo"]  == DBNull.Value ? string.Empty : Convert.ToString(rdr["TaxNo"]);
        return contragent;  
    }


    #endregion
}