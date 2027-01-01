using Google.Protobuf.WellKnownTypes;
using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.SalePurchaseType;
using GrpcCommonNet.Proto.Utils;
using GrpcCommonNet.Service.Models;
using MySql.Data.MySqlClient;
using Mysqlx.Crud;
using MySqlX.XDevAPI.Common;
using Org.BouncyCastle.Asn1.Ocsp;
using System.Data;
using System.Data.Common;
using System.Net.NetworkInformation;
using System.Text.Json;
using ZstdSharp.Unsafe;

public class SalePurchaseTypeRepository
{
    private readonly string _connectionString = "";
    private readonly ILogger<SalePurchaseTypeRepository> _logger;

    #region  Таблица типов продаж/покупок
    public SalePurchaseTypeRepository(ILogger<SalePurchaseTypeRepository> logger, IConfiguration configuration)
    {
        _logger = logger;
        _connectionString = configuration.GetConnectionString("MySql");
    }

    public async Task<SalePurchaseType> GetSalePurchaseTypeAsync(SalePurchaseTypeRequest request, UserData userData)
    {
        SalePurchaseType salePurchaseType = new SalePurchaseType();
        try
        {
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();
            using var cmd = conn.CreateCommand();

            cmd.CommandText = @$"
select 
    spc.*,
    cu.Abbrev  CurrencyCode,  -- валюта страны
    mcu.Abbrev CurrencyMainCode, -- основная валюта
    scu.Abbrev CurrencySalaryCode, -- валюта выдачи з/п
    ccu.Abbrev CurrencyCrossCode, -- кросс-валюта
    g.location_name AS Country_Name, CASE WHEN JSON_TYPE(JSON_EXTRACT(g.location_data, '$.Code2')) = 'STRING' THEN JSON_UNQUOTE(JSON_EXTRACT(g.location_data, '$.Code2')) END AS Country_Code2
FROM global_db.rfr_country_currency spc 
    left join global_db.rfr_currency cu on cu.currencyId = spc.currencyId
    left join global_db.rfr_currency mcu on spc.main_currency_Id = mcu.currencyId
    left join global_db.rfr_currency scu on spc.salary_currency_Id = scu.currencyId
    left join global_db.rfr_currency ccu on spc.cross_rate_currency_id = ccu.currencyId
    left join global_db.locations g on g.location_id = spc.ID_M_GEOCOUNTRY
WHERE 1 = 1
    and spc.id = {request.Id};"
            ;

            using var reader = await cmd.ExecuteReaderAsync();
            if (await reader.ReadAsync())
                salePurchaseType = FillSalePurchaseType(reader);
            else return null;
        }
        catch (Exception ex)
        {
            _logger.LogError(ex, "Error in GetSalePurchaseType: " + ex.Message);
            throw;
        }

        return salePurchaseType;
    }

    public async Task<List<SalePurchaseType>> ListSalePurchaseTypeAsync(ListSalePurchaseTypeRequest request, UserData userData)
    {
        List<SalePurchaseType> listSalePurchaseType = new List<SalePurchaseType>();
        try
        {
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();
            using var cmd = conn.CreateCommand();

            cmd.CommandText = @$"
select 
    spc.*,
    cu.Abbrev  CurrencyCode,  -- валюта страны
    mcu.Abbrev CurrencyMainCode, -- основная валюта
    scu.Abbrev CurrencySalaryCode, -- валюта выдачи з/п
    ccu.Abbrev CurrencyCrossCode, -- кросс-валюта
    g.location_name AS Country_Name, CASE WHEN JSON_TYPE(JSON_EXTRACT(g.location_data, '$.Code2')) = 'STRING' THEN JSON_UNQUOTE(JSON_EXTRACT(g.location_data, '$.Code2')) END AS Country_Code2
FROM global_db.rfr_country_currency spc 
    left join global_db.rfr_currency cu on cu.currencyId = spc.currencyId
    left join global_db.rfr_currency mcu on spc.main_currency_Id = mcu.currencyId
    left join global_db.rfr_currency scu on spc.salary_currency_Id = scu.currencyId
    left join global_db.rfr_currency ccu on spc.cross_rate_currency_id = ccu.currencyId
    left join global_db.locations g on g.location_id = spc.ID_M_GEOCOUNTRY
WHERE 1 = 1
    and (ifnull(@name,'') = '' or spc.comment like CONCAT('%',@name,'%'))
";
            cmd.Parameters.AddWithValue("@name", request.Name);
            using var reader = await cmd.ExecuteReaderAsync();
            while (reader.Read())
            {
                SalePurchaseType salePurchaseType = new SalePurchaseType();
                salePurchaseType = FillSalePurchaseType(reader);
                listSalePurchaseType.Add(salePurchaseType);
            }
            return listSalePurchaseType;
        }
        catch (Exception ex)
        {
            throw new Exception("Ошибка в ListSalePurchaseTypeAsync: " + ex.Message);
        }
    }

    /// <summary>Создание типа (global_db.SalePurchaseType_Create). Возвращает созданную запись.</summary>
    public async Task<SalePurchaseType> CreateSalePurchaseTypeAsync(CreateSalePurchaseTypeRequest request, UserData userData)
    {
        int id;
        using (var conn = new MySqlConnection(_connectionString))
        {
            await conn.OpenAsync();
            using var cmd = new MySqlCommand("global_db.SalePurchaseType_Create", conn) { CommandType = CommandType.StoredProcedure };
            AddFields(cmd, request.SalePurchaseType);
            cmd.Parameters.Add(new MySqlParameter("p_id", MySqlDbType.Int32) { Direction = ParameterDirection.Output });
            await cmd.ExecuteNonQueryAsync();
            id = Convert.ToInt32(cmd.Parameters["p_id"].Value);
        }
        return await GetSalePurchaseTypeAsync(new SalePurchaseTypeRequest { Id = id }, userData);
    }

    /// <summary>
    /// Изменение типа: маска "checked" или "confirmed" — только отметка (global_db.SalePurchaseType_SetState),
    /// "currencies_using" — только список используемых валют (global_db.SalePurchaseType_SetCurrencies), без маски — наименование, страна и валюты
    /// (global_db.SalePurchaseType_Update). Возвращает запись из БД.
    /// </summary>
    public async Task<SalePurchaseType> UpdateSalePurchaseTypeAsync(UpdateSalePurchaseTypeRequest request, UserData userData)
    {
        using (var conn = new MySqlConnection(_connectionString))
        {
            await conn.OpenAsync();
            bool onlyCurrencies = request.FieldMask?.Paths.Contains("currencies_using") == true;
            bool setChecked = request.FieldMask?.Paths.Contains("checked") == true;
            bool setConfirmed = request.FieldMask?.Paths.Contains("confirmed") == true;
            bool onlyState = setChecked || setConfirmed;
            string procedure = onlyState ? "SalePurchaseType_SetState"
                : onlyCurrencies ? "SalePurchaseType_SetCurrencies" : "SalePurchaseType_Update";
            using var cmd = new MySqlCommand("global_db." + procedure, conn) { CommandType = CommandType.StoredProcedure };
            cmd.Parameters.AddWithValue("p_id", request.SalePurchaseType.Id ?? 0);
            if (onlyState)
            {
                cmd.Parameters.AddWithValue("p_checked", setChecked ? (request.SalePurchaseType.Checked ? 1 : 0) : null);
                cmd.Parameters.AddWithValue("p_confirmed", setConfirmed ? (request.SalePurchaseType.Confirmed ? 1 : 0) : null);
                cmd.Parameters.AddWithValue("p_user_id", Convert.ToInt32(userData.UserId));
            }
            else if (onlyCurrencies)
                cmd.Parameters.AddWithValue("p_currency_ids", JsonSerializer.Serialize(request.SalePurchaseType.CurrenciesUsing.Select(c => c.Id)));
            else
                AddFields(cmd, request.SalePurchaseType);
            await cmd.ExecuteNonQueryAsync();
        }
        return await GetSalePurchaseTypeAsync(new SalePurchaseTypeRequest { Id = request.SalePurchaseType.Id }, userData);
    }

    /// <summary>Поля карточки типа. Не заданные страна и валюты — 0, об этом сообщит проверка в процедуре.</summary>
    private static void AddFields(MySqlCommand cmd, SalePurchaseType type)
    {
        cmd.Parameters.AddWithValue("p_name", type.Name);
        cmd.Parameters.AddWithValue("p_country_id", type.Country?.Id ?? 0);
        cmd.Parameters.AddWithValue("p_currency_id", type.Currency?.Id ?? 0);
        cmd.Parameters.AddWithValue("p_main_id", type.CurrencyMain?.Id ?? 0);
        cmd.Parameters.AddWithValue("p_salary_id", type.CurrencySalary?.Id ?? 0);
        cmd.Parameters.AddWithValue("p_cross_id", type.CurrencyCross?.Id ?? 0);
    }

    public async Task<List<int>> DeleteSalePurchaseTypeAsync(DeleteSalePurchaseTypeRequest request, UserData userData)
    {
        DeleteSalePurchaseTypeResponse deletePurchaseType = new DeleteSalePurchaseTypeResponse();
        try
        {

        }
        catch (Exception ex)
        {
            _logger.LogError(ex, "Error in DeleteSalePurchaseType: " + ex.Message);
            throw;
        }
        return new List<int>();
    }

    #endregion


    #region Таблица валют курсов в типах продаж/покупок

    public async Task<SalePurchaseRate> GetSalePurchaseRateAsync(SalePurchaseRateRequest request, UserData userData) =>
        await ReadRateAsync(request.Rate?.Id ?? 0);

    /// <summary>Курсы типа за период, новые сверху.</summary>
    public async Task<List<SalePurchaseRate>> ListSalePurchaseRateAsync(ListSalePurchaseRateRequest request, UserData userData)
    {
        try
        {
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();
            return await ReadRatesAsync(conn, request.SalePurchaseType?.Id ?? 0,
                request.DateStart.ToDateTime().ToLocalTime(), request.DateEnd.ToDateTime().ToLocalTime());
        }
        catch (Exception ex)
        {
            throw new Exception("Ошибка в ListSalePurchaseRateAsync: " + ex.Message, ex);
        }
    }

    /// <summary>Новые курсы (global_db.SalePurchaseRate_Create). Возвращает запись из БД.</summary>
    public async Task<SalePurchaseRate> CreateSalePurchaseRateAsync(CreateSalePurchaseRateRequest request, UserData userData)
    {
        int id;
        using (var conn = new MySqlConnection(_connectionString))
        {
            await conn.OpenAsync();
            using var cmd = new MySqlCommand("global_db.SalePurchaseRate_Create", conn) { CommandType = CommandType.StoredProcedure };
            cmd.Parameters.AddWithValue("p_type_id", request.Rate.SalePurchaseType?.Id ?? 0);
            AddFields(cmd, request.Rate);
            cmd.Parameters.Add(new MySqlParameter("p_id", MySqlDbType.Int32) { Direction = ParameterDirection.Output });
            await cmd.ExecuteNonQueryAsync();
            id = Convert.ToInt32(cmd.Parameters["p_id"].Value);
        }
        return await ReadRateAsync(id);
    }

    /// <summary>
    /// Изменение курсов: маска "checked" или "confirmed" — только отметка (global_db.SalePurchaseRate_SetState),
    /// без маски — сами курсы (global_db.SalePurchaseRate_Update). Возвращает запись из БД.
    /// </summary>
    public async Task<SalePurchaseRate> UpdateSalePurchaseRateAsync(UpdateSalePurchaseRateRequest request, UserData userData)
    {
        int id = request.Rate.Id ?? 0;
        using (var conn = new MySqlConnection(_connectionString))
        {
            await conn.OpenAsync();
            bool setChecked = request.FieldMask?.Paths.Contains("checked") == true;
            bool setConfirmed = request.FieldMask?.Paths.Contains("confirmed") == true;
            bool onlyState = setChecked || setConfirmed;
            using var cmd = new MySqlCommand(onlyState ? "global_db.SalePurchaseRate_SetState" : "global_db.SalePurchaseRate_Update", conn)
                { CommandType = CommandType.StoredProcedure };
            cmd.Parameters.AddWithValue("p_id", id);
            if (onlyState)
            {
                cmd.Parameters.AddWithValue("p_checked", setChecked ? (request.Rate.Checked ? 1 : 0) : null);
                cmd.Parameters.AddWithValue("p_confirmed", setConfirmed ? (request.Rate.Confirmed ? 1 : 0) : null);
                cmd.Parameters.AddWithValue("p_user_id", Convert.ToInt32(userData.UserId));
            }
            else
                AddFields(cmd, request.Rate);
            await cmd.ExecuteNonQueryAsync();
        }
        return await ReadRateAsync(id);
    }

    /// <summary>
    /// Удаление по одному (global_db.SalePurchaseRate_Delete): отказ по одной записи не мешает остальным.
    /// Возвращает Id неудалённых и причины отказа.
    /// </summary>
    public async Task<(List<int> Ids, List<string> Reasons)> DeleteSalePurchaseRateAsync(DeleteSalePurchaseRateRequest request, UserData userData)
    {
        var undeleted = new List<int>();
        var reasons = new List<string>();
        using var conn = new MySqlConnection(_connectionString);
        await conn.OpenAsync();
        foreach (int id in request.Ids)
        {
            try
            {
                using var cmd = new MySqlCommand("global_db.SalePurchaseRate_Delete", conn) { CommandType = CommandType.StoredProcedure };
                cmd.Parameters.AddWithValue("p_id", id);
                await cmd.ExecuteNonQueryAsync();
            }
            catch (MySqlException ex)
            {
                undeleted.Add(id);
                reasons.Add(ex.Message);
            }
        }
        return (undeleted, reasons);
    }

    private static void AddFields(MySqlCommand cmd, SalePurchaseRate rate)
    {
        var rates = (rate.SalePurchaseType?.CurrenciesUsing ?? new Google.Protobuf.Collections.RepeatedField<CurrencyUsing>())
            .Select(c => new { id = c.Id, rate1 = MyConvert.ToDecimal(c.Rate1), rate2 = MyConvert.ToDecimal(c.Rate2) });

        cmd.Parameters.AddWithValue("p_date", rate.Date == null ? null : rate.Date.ToDateTime().ToLocalTime().Date);
        cmd.Parameters.AddWithValue("p_rates", JsonSerializer.Serialize(rates));
        cmd.Parameters.AddWithValue("p_salary_rate", MyConvert.ToDecimal(rate.SalaryRate));
        cmd.Parameters.AddWithValue("p_bank_res", MyConvert.ToDecimal(rate.BankToCashRes));
        cmd.Parameters.AddWithValue("p_bank_nonres", MyConvert.ToDecimal(rate.BankToCashNonres));
        cmd.Parameters.AddWithValue("p_cash_bank", MyConvert.ToDecimal(rate.CashToBank));
        cmd.Parameters.AddWithValue("p_vat", MyConvert.ToDecimal(rate.Vat));
        cmd.Parameters.AddWithValue("p_oncost", MyConvert.ToDecimal(rate.OnCost));
        cmd.Parameters.AddWithValue("p_maxprofit", MyConvert.ToDecimal(rate.MaxProfit));
        cmd.Parameters.AddWithValue("p_comment", rate.Comment);
    }

    /// <summary>Запись курсов по Id; null — нет такой.</summary>
    private async Task<SalePurchaseRate?> ReadRateAsync(int id)
    {
        using var conn = new MySqlConnection(_connectionString);
        await conn.OpenAsync();
        int typeId;
        DateTime date;
        using (var cmd = new MySqlCommand(
            "select r.country_currency_id, r.priceparams_date from global_db.rfr_price_params r where r.priceparams_id = @id", conn))
        {
            cmd.Parameters.AddWithValue("@id", id);
            using var rdr = await cmd.ExecuteReaderAsync();
            if (!await rdr.ReadAsync()) return null;
            typeId = rdr.GetInt32(0);
            date = rdr.GetDateTime(1);
        }
        return (await ReadRatesAsync(conn, typeId, date, date)).FirstOrDefault(r => r.Id == id);
    }

    /// <summary>
    /// Курсы типа за период (global_db.refresh_priceparams). Курс ЦБ — основной валюты типа к валюте страны,
    /// через кросс-валюту, если она задана.
    /// </summary>
    private async Task<List<SalePurchaseRate>> ReadRatesAsync(MySqlConnection conn, int typeId, DateTime from, DateTime to)
    {
        int mainId, crossId;
        using (var cmd = new MySqlCommand(
            "select ifnull(t.main_currency_id, 0), ifnull(t.cross_rate_currency_id, 0) from global_db.rfr_country_currency t where t.id = @id", conn))
        {
            cmd.Parameters.AddWithValue("@id", typeId);
            using var rdr = await cmd.ExecuteReaderAsync();
            if (!await rdr.ReadAsync()) throw new InvalidOperationException("Тип продажи/покупки не найден");
            mainId = Convert.ToInt32(rdr.GetValue(0));
            crossId = Convert.ToInt32(rdr.GetValue(1));
        }

        var list = new List<SalePurchaseRate>();
        using (var cmd = new MySqlCommand("global_db.refresh_priceparams", conn) { CommandType = CommandType.StoredProcedure })
        {
            cmd.Parameters.AddWithValue("_CountryCurrId", typeId);
            cmd.Parameters.AddWithValue("_MainCurrId", mainId);
            cmd.Parameters.AddWithValue("_PerCrossRate", crossId);
            cmd.Parameters.AddWithValue("_BeginDate", from);
            cmd.Parameters.AddWithValue("_EndDate", to);
            using var rdr = await cmd.ExecuteReaderAsync();
            while (await rdr.ReadAsync()) list.Add(FillSalePurchaseRate(rdr));
        }
        return list;
    }

    #endregion


    #region Внутренние технические методы

    public SalePurchaseType FillSalePurchaseType(DbDataReader rdr)
    {
        SalePurchaseType salePurchaseType = new SalePurchaseType();
        salePurchaseType.Country = new Location();
        salePurchaseType.Currency = new Currency();

        if (HasColumn(rdr, "id")) { salePurchaseType.Id = rdr["id"] == DBNull.Value ? null : Convert.ToInt32(rdr["id"]); }
        if (HasColumn(rdr, "comment")) { salePurchaseType.Name = rdr["comment"].ToString(); }
        if (HasColumn(rdr, "ID_M_COUNTRY")) { salePurchaseType.Country.Id = rdr["ID_M_COUNTRY"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["ID_M_COUNTRY"]); }
        if (HasColumn(rdr, "Country_Name")) { salePurchaseType.Country.Name = rdr["Country_Name"].ToString(); }
        if (HasColumn(rdr, "Country_Code2")) { salePurchaseType.Country.Code2 = rdr["Country_Code2"].ToString(); }
        if (HasColumn(rdr, "currencyId")) { salePurchaseType.Currency.Id = rdr["currencyId"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["currencyId"]); }
        if (HasColumn(rdr, "CurrencyCode")) { salePurchaseType.Currency.Abbrev = rdr["CurrencyCode"].ToString(); }

        if (HasColumn(rdr, "main_currency_id")) 
        {
            if (salePurchaseType.CurrencyMain == null) salePurchaseType.CurrencyMain = new Currency();
            salePurchaseType.CurrencyMain.Id = rdr["main_currency_id"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["main_currency_id"]);
        }
        if (HasColumn(rdr, "CurrencyMainCode"))
        {
            if (salePurchaseType.CurrencyMain == null) salePurchaseType.CurrencyMain = new Currency();
            salePurchaseType.CurrencyMain.Abbrev = rdr["CurrencyMainCode"].ToString();
        }

        if (HasColumn(rdr, "salary_currency_id")) 
        {
            if (salePurchaseType.CurrencySalary == null) salePurchaseType.CurrencySalary = new Currency();
            salePurchaseType.CurrencySalary.Id = rdr["salary_currency_id"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["salary_currency_id"]);
        }
        if (HasColumn(rdr, "CurrencySalaryCode"))
        {
            if (salePurchaseType.CurrencySalary == null) salePurchaseType.CurrencySalary = new Currency();
            salePurchaseType.CurrencySalary.Abbrev = rdr["CurrencySalaryCode"].ToString();
        }

        if (HasColumn(rdr, "cross_rate_currency_id"))
        {
            if (salePurchaseType.CurrencyCross== null) salePurchaseType.CurrencyCross = new Currency();
            salePurchaseType.CurrencyCross.Id = rdr["cross_rate_currency_id"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["cross_rate_currency_id"]);
        }
        if (HasColumn(rdr, "CurrencyCrossCode"))
        {
            if (salePurchaseType.CurrencyCross == null) salePurchaseType.CurrencyCross = new Currency();
            salePurchaseType.CurrencyCross.Abbrev = rdr["CurrencyCrossCode"].ToString();
        }
        // Неправильный вариант - к удалению
        if (HasColumn(rdr, "currency_in_use")) 
        {
            string json = rdr["currency_in_use"].ToString() ?? "";
            if (!string.IsNullOrWhiteSpace(json))
            {
                var value = Google.Protobuf.WellKnownTypes.Value.Parser.ParseJson(json);
                var st = new Google.Protobuf.WellKnownTypes.Struct();
                st.Fields["currency_in_use"] = value;
                salePurchaseType.Data = st;
            }
        }

        if (HasColumn(rdr, "currency_in_use"))
        {
            if (!rdr.IsDBNull("currency_in_use"))
            {
                //string jsonString = rdr["currency_in_use"].ToString();
                List<CurrencyUsing> list = JsonSerializer.Deserialize<List<CurrencyUsing>>(rdr["currency_in_use"].ToString(), new JsonSerializerOptions
                {
                    PropertyNameCaseInsensitive = true // Чтобы id смапился на Id, а code на Code
                });

                salePurchaseType.CurrenciesUsing.AddRange(list);
            }
        }

        if (HasColumn(rdr, "confirmed")) 
            salePurchaseType.Confirmed = rdr["confirmed"] == DBNull.Value ? false : Convert.ToBoolean(rdr["confirmed"]);
        if (HasColumn(rdr, "checked"))          // со скрипта 81
            salePurchaseType.Checked = rdr["checked"] != DBNull.Value && Convert.ToBoolean(rdr["checked"]);
        if (HasColumn(rdr, "by_default"))
            salePurchaseType.Default = rdr["by_default"] == DBNull.Value ? false : Convert.ToBoolean(rdr["by_default"]);
        if (HasColumn(rdr, "conf_id")) 
        { 
            if (salePurchaseType.MetaData == null) salePurchaseType.MetaData = new MetaData();
            salePurchaseType.MetaData.ConfirmedUserid = rdr["conf_id"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["conf_id"]);
        }
        if (HasColumn(rdr, "ID_M_GEOCOUNTRY")) 
        {
            if (salePurchaseType.Country == null) salePurchaseType.Country = new Location();
            salePurchaseType.Country.Id = rdr["ID_M_GEOCOUNTRY"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["ID_M_GEOCOUNTRY"]);
        }
        if (HasColumn(rdr, "Country_Name"))
        {
            if (salePurchaseType.Country == null) salePurchaseType.Country = new Location();
            salePurchaseType.Country.Name = rdr["Country_Name"].ToString();
        }


        return salePurchaseType;
    }

    public SalePurchaseRate FillSalePurchaseRate(DbDataReader rdr)
    {
        SalePurchaseRate s = new SalePurchaseRate();
        s.SalePurchaseType = new SalePurchaseType();
        s.MetaData = new MetaData();

        if (HasColumn(rdr, "id")) { s.Id = Convert.ToInt32(rdr["id"]); }
        if (HasColumn(rdr, "CountryCurrId")) { s.SalePurchaseType.Id = Convert.ToInt32(rdr["CountryCurrId"]); }
        if (HasColumn(rdr, "date")) { s.Date = Convert.ToDateTime(rdr["date"]).ToUniversalTime().ToTimestamp(); }
        if (HasColumn(rdr, "CBRate")) { s.RateCb = rdr.IsDBNull("CBRate") ? MyConvert.ToDecimalValue(0) : MyConvert.ToDecimalValue(Convert.ToDecimal(rdr["CBRate"])); }

        if (HasColumn(rdr, "priceparams_json") && !rdr.IsDBNull("priceparams_json"))
        {
            using JsonDocument json = JsonDocument.Parse(rdr["priceparams_json"].ToString() ?? "[]");
            if (json.RootElement.ValueKind == JsonValueKind.Array)
                foreach (JsonElement item in json.RootElement.EnumerateArray())
                    s.SalePurchaseType.CurrenciesUsing.Add(new CurrencyUsing
                    {
                        Id = item.TryGetProperty("id", out JsonElement id) && id.ValueKind == JsonValueKind.Number ? id.GetInt32() : 0,
                        Code = item.TryGetProperty("code", out JsonElement code) ? code.ToString() : string.Empty,
                        Rate1 = MyConvert.ToDecimalValue(JsonDecimal(item, "rate1")),
                        Rate2 = MyConvert.ToDecimalValue(JsonDecimal(item, "rate2"))
                    });
        }
        if (HasColumn(rdr, "Comment")) { s.Comment = rdr["Comment"].ToString(); }

        if (HasColumn(rdr, "SalaryRate")) { s.SalaryRate = rdr.IsDBNull("SalaryRate") ? MyConvert.ToDecimalValue(0): MyConvert.ToDecimalValue(Convert.ToDecimal(rdr["SalaryRate"])); }
        if (HasColumn(rdr, "BankToCashRes")) { s.BankToCashRes = rdr.IsDBNull("BankToCashRes") ? MyConvert.ToDecimalValue(0): MyConvert.ToDecimalValue(Convert.ToDecimal(rdr["BankToCashRes"])); }
        if (HasColumn(rdr, "BankToCashNonres")) { s.BankToCashNonres = rdr.IsDBNull("BankToCashNonres") ? MyConvert.ToDecimalValue(0) : MyConvert.ToDecimalValue(Convert.ToDecimal(rdr["BankToCashNonres"])); }
        if (HasColumn(rdr, "CashToBank")) { s.CashToBank = rdr.IsDBNull("CashToBank") ? MyConvert.ToDecimalValue(0) : MyConvert.ToDecimalValue(Convert.ToDecimal(rdr["CashToBank"])); }
        if (HasColumn(rdr, "Vat")) { s.Vat = rdr.IsDBNull("Vat") ? MyConvert.ToDecimalValue(0) : MyConvert.ToDecimalValue(Convert.ToDecimal(rdr["Vat"])); }
        if (HasColumn(rdr, "Oncost")) { s.OnCost = rdr.IsDBNull("Oncost") ? MyConvert.ToDecimalValue(0) : MyConvert.ToDecimalValue(Convert.ToDecimal(rdr["Oncost"])); }
        if (HasColumn(rdr, "MaxProfit")) { s.MaxProfit = rdr.IsDBNull("MaxProfit") ? MyConvert.ToDecimalValue(0) : MyConvert.ToDecimalValue(Convert.ToDecimal(rdr["MaxProfit"])); }

        if (HasColumn(rdr, "Checked")) { s.Checked = rdr.IsDBNull("Checked") ? false: Convert.ToBoolean(rdr["Checked"]); }
        if (HasColumn(rdr, "Confirmed")) { s.Confirmed = rdr.IsDBNull("Confirmed") ? false : Convert.ToBoolean(rdr["Confirmed"]); }

        if (HasColumn(rdr, "CheckDate")) { s.MetaData.CheckedAt = rdr.IsDBNull("CheckDate")? null: Convert.ToDateTime(rdr["CheckDate"]).ToUniversalTime().ToTimestamp(); }
        if (HasColumn(rdr, "CheckerId")) { s.MetaData.CheckedUserid = rdr.IsDBNull("CheckerId")? null: Convert.ToInt32(rdr["CheckerId"]); }
        if (HasColumn(rdr, "CheckName")) { s.MetaData.CheckedBy = Convert.ToString(rdr["CheckName"]); }
        if (HasColumn(rdr, "CheckUserName")) { s.MetaData.CheckedName = Convert.ToString(rdr["CheckUserName"]); }

        if (HasColumn(rdr, "ConfDate")) { s.MetaData.ConfirmedAt = rdr.IsDBNull("ConfDate") ? null : Convert.ToDateTime(rdr["ConfDate"]).ToUniversalTime().ToTimestamp(); }
        if (HasColumn(rdr, "ConfirmerId")) { s.MetaData.ConfirmedUserid = rdr.IsDBNull("ConfirmerId") ? null: Convert.ToInt32(rdr["ConfirmerId"]); }
        if (HasColumn(rdr, "ConfName")) { s.MetaData.ConfirmedBy = Convert.ToString(rdr["ConfName"]); }
        if (HasColumn(rdr, "ConfUserName")) { s.MetaData.ConfirmedName = Convert.ToString(rdr["ConfUserName"]); }

        return s;
    }

    private static decimal JsonDecimal(JsonElement item, string name) =>
        item.TryGetProperty(name, out JsonElement value) && value.ValueKind == JsonValueKind.Number ? value.GetDecimal() : 0m;

    private bool HasColumn(DbDataReader reader, string columnName)
    {
        bool result = true;
        try
        {
            int i = reader.GetOrdinal(columnName);
            result = true;
        }
        catch
        {
            result = false;
        }

        return result;
    }

    #endregion
   
}