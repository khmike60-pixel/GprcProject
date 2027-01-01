using Google.Protobuf.WellKnownTypes;
using Grpc.Core;
using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.Contract;
using GrpcCommonNet.Proto.Utils;
using GrpcCommonNet.Service.Models;
using GrpcCommonNet.Service.Repository;
using MySql.Data.MySqlClient;
using Mysqlx.Crud;
using MySqlX.XDevAPI.Common;
using System;
using System.Data;
using System.Data.Common;
using System.Diagnostics.Contracts;
using System.Reflection.Metadata;
using System.Text;
using System.Xml.Linq;
using Contract = GrpcCommonNet.Library.Contract.Contract;

/// <summary>
/// Контракты: реестр документов (hubtrade.doc_registry) + contracts, contractlines.
/// Чтение — через представление hubtrade.v_contracts (прежние имена колонок: contract_Number,
/// contract_SellerId, Sum ...). Запись — процедуры Sql/Contracts/Contract_*, ContractLine_*.
/// Статусы контракта — общие процедуры реестра (DocumentStatusServices: Get/Set/RevertDocumentStatus).
/// </summary>
public class ContractRepository
{
    private readonly string _connectionString = "";
    private readonly ILogger<ContractRepository> _logger;

    public ContractRepository(ILogger<ContractRepository> logger, IConfiguration configuration)
    {
        _logger = logger;
        _connectionString = configuration.GetConnectionString("MySql");
    }

    #region Методы работы с контрактами

    public async Task<Contract> GetByIdAsync(int id)
    {
        try
        {
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();
            using var cmd = conn.CreateCommand();
            cmd.CommandText = $@"
                        SELECT 
                            c.* , 
                            -- l.*, 
                            -- u.Short,
                            cu.Abbrev, t.DocumentType_Name, t.DocumentType_Code as DocumentType_Code,
                            t.DocumentType_Form as DocumentType_Form
                        FROM hubtrade.v_contracts c 
                            LEFT JOIN global_db.rfr_currency cu ON cu.currencyId = c.currencyId
                            left join hubtrade.documenttypes t ON c.DocumentType_Id = t.DocumentType_Id
                            -- LEFT JOIN hubtrade.contractlines l ON c.contract_id = l.contract_Id
                            -- LEFT JOIN global_db.rfr_units u ON l.UnitId = u.UnitId
                        WHERE 1=1
                            and c.contract_id = {id}";
            using var rdr = await cmd.ExecuteReaderAsync();
            Contract contract = new Contract();

            if (await rdr.ReadAsync())
            {
                contract = FillContract(rdr);
            }
            return contract;
        }
        catch (Exception ex)
        {
            _logger.LogError(ex, "Error in GetByIdAsync: " + ex.Message);
            throw;
        }

    }

    public async Task<Contract> GetContractFullAsync(GetContractRequest request)
    {
        try
        {
            bool noDeletedLines = request.NoDeletedLines;
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();
            using var cmd = conn.CreateCommand();
            cmd.CommandText = $@"
                SELECT 
                    c.* ,
                    if(cd.ContractDoc_Id is not null, true, false) as haveDoc,
                    cu.Abbrev, 
                    t.DocumentType_Name as DocumentType_Name, 
                    t.DocumentType_Code as DocumentType_Code,
                    t.DocumentType_Form as DocumentType_Form
                FROM hubtrade.v_contracts c 
                    LEFT JOIN global_db.rfr_currency cu ON cu.currencyId = c.currencyId
                    left join hubtrade.documenttypes t ON c.DocumentType_Id = t.DocumentType_Id
                    left join hubtrade.contractdocs cd on cd.contract_id = c.contract_id  
                WHERE 1=1
                    and c.contract_id = {request.ContractId};
                SELECT
                    l.contractline_id line_id, l.contractline_order line_order, l.operation, l.contract_id,
                    l.contractline_Name line_Name, l.rfr_MGoodGroupId line_product_id, l.UnitId line_Unit_Id, u.Short line_Unit_Name, 
                    l.contractline_qty line_qty, l.contractline_price line_price, 
                    l.contractline_vat_prc line_vat_per, 
                    if(l.Operation = 'удалена', 0, l.contractline_amount) line_amount, 
                    if(l.Operation = 'удалена', 0, l.contractline_sumvat) line_sum_vat, 
                    if(l.Operation = 'удалена', 0, l.contractline_sum) line_sum,
                    u.Short
                FROM hubtrade.contractlines l
                    left join global_db.rfr_units u on l.UnitId = u.UnitId
                where 1 = 1
                    and l.contract_id = {request.ContractId}
                    and (!{noDeletedLines} or l.Operation != 'удалена');
                ";
            using var rdr = await cmd.ExecuteReaderAsync();
            Contract contract = new Contract();

            if (await rdr.ReadAsync())
            {
                contract = FillContract(rdr);
            }
            if (await rdr.NextResultAsync())
            {
                while (await rdr.ReadAsync())
                {
                    contract.Lines.Add(FillLine(rdr));
                }

            }

            return contract;

        }
        catch (Exception ex)
        {
            _logger.LogError(ex, "Error in GetByIdAsync: " + ex.Message);
            throw;
        }

    }


    public async Task<List<Contract>> GetListAsync(ListContractsRequest request)
    {
        try
        {
            DateTime dateStart = request.StartDate == null ? DateTime.MinValue : request.StartDate.ToDateTime().ToLocalTime();
            DateTime dateEnd = request.EndDate == null ? DateTime.MaxValue : request.EndDate.ToDateTime().ToLocalTime();
            Contragent buyer = request.Buyer;
            Contragent seller = request.Seller;
            int stateFrom = request.StateFrom;
            int stateTo = request.StateTo;
            bool withAdd = request.WithAdd;


            List<Contract> contracts = new List<Contract>();
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();
            using var cmd = conn.CreateCommand();
            cmd.CommandText = $@"
            WITH curr_contracts AS (
                SELECT 
                    c.contract_id,
                    c.contract_rootid,
                    c.contract_date,
                    c.contract_number,
                    c.DocumentType_Id,
                    c.CurrencyId,
                    c.sum,
                    ROW_NUMBER() OVER (
                        PARTITION BY COALESCE(c.contract_rootid, c.contract_id) 
                        ORDER BY c.contract_date DESC, c.contract_id
                    ) AS rn
                FROM hubtrade.v_contracts c
            )
            select 
                c.contract_id,
                t.DocumentType_Name as DocumentType_Name,
                t.DocumentType_Code as DocumentType_Code,
                t.DocumentType_Form as DocumentType_Form,
                c.contract_Date as Date,
                curr.sum,
                c.contract_RootId as RootId,
                cu.Abbrev as Abbrev,
                c.*	
            from hubtrade.v_contracts c  
                right join curr_contracts curr on COALESCE(curr.contract_rootid, curr.contract_id) = c.contract_id
                left join hubtrade.documenttypes t on t.DocumentType_Id = c.DocumentType_Id
                left join global_db.rfr_currency cu ON cu.currencyId = c.currencyId
            where 1 = 1 
                and c.contract_Date >= @startdate and c.contract_Date <= @enddate
                and curr.rn = 1

            union

            select 
                c.contract_id,
                t.DocumentType_Name as DocumentType_Name,
                t.DocumentType_Code as DocumentType_Code,
                t.DocumentType_Form as DocumentType_Form,
                c.contract_Date as Date,
                c.Sum,
                c.contract_RootId as RootId,
                cu.Abbrev as Abbrev,
                c.*
            from hubtrade.v_contracts c
                left join hubtrade.documenttypes t on t.DocumentType_Id = c.DocumentType_Id
                left join global_db.rfr_currency cu ON cu.currencyId = c.currencyId
            where 
                1 = 1
                and ifnull(@withAdd,false)
                and c.contract_Date >= @startdate and c.contract_Date <= @enddate
                and c.contract_RootId is not null

            order by RootId, Date desc;
                        ";

            cmd.Parameters.AddWithValue("@startdate", dateStart);
            cmd.Parameters.AddWithValue("@enddate", dateEnd);
            cmd.Parameters.AddWithValue("@withAdd", withAdd);

            using var rdr = await cmd.ExecuteReaderAsync();

            while (await rdr.ReadAsync())
                contracts.Add(FillContract(rdr));

            return contracts;
        }
        catch (Exception ex)
        {
            _logger.LogError(ex, "Error in GetListAsync: " + ex.Message);
            throw;
        }
    }

    public async Task<List<Contract>> GetContractHistoryAsync(int id)
    {
        try
        {
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();
            using var cmd = conn.CreateCommand();
            cmd.CommandText = $@"
                with root_contract as (
	                select 
		                COALESCE(c.contract_rootid, c.contract_id) root
	                from hubtrade.v_contracts c
	                where 1= 1 
		                and c.contract_id = {id}
                    )
                select
	                cu.Abbrev, 
	                t.DocumentType_Name, t.DocumentType_Code as DocumentType_Code, t.DocumentType_Form as DocumentType_Form,
	                c.*
                from hubtrade.v_contracts c 
	                left join root_contract r on COALESCE(c.contract_rootid, c.contract_id) = r.root
                    LEFT JOIN global_db.rfr_currency cu ON cu.currencyId = c.currencyId
	                LEFT JOIN hubtrade.documenttypes t ON c.DocumentType_Id = t.DocumentType_Id
                where COALESCE(c.contract_rootid, c.contract_id) = r.root
                order by c.contract_Date desc;
                ";
            using var rdr = await cmd.ExecuteReaderAsync();

            List<Contract> contracts = new List<Contract>();
            while (await rdr.ReadAsync())
            {
                contracts.Add(FillContract(rdr));
            }

            return contracts;
        }
        catch (Exception ex)
        {
            _logger.LogError(ex, "Error in GetContractIerarchAsync: " + ex.Message);
            throw;
        }
    }

    // Чтение одного контракта после записи (реестр + contracts: hubtrade.v_contracts)
    private const string ContractSelect = @"
        SELECT
            c.* ,
            if(cd.ContractDoc_Id is not null, true, false) as haveDoc,
            cu.Abbrev,
            t.DocumentType_Name as DocumentType_Name,
            t.DocumentType_Code as DocumentType_Code,
            t.DocumentType_Form as DocumentType_Form
        FROM hubtrade.v_contracts c
            LEFT JOIN global_db.rfr_currency cu ON cu.currencyId = c.currencyId
            left join hubtrade.documenttypes t ON c.DocumentType_Id = t.DocumentType_Id
            left join hubtrade.contractdocs cd on cd.contract_id = c.contract_id
        WHERE c.contract_id = @Id";

    // Поля контракта для Contract_Update — прежние имена колонок (как MappingContract).
    // Полное изменение (без маски): все, кроме расчётных счетов (их ставит процедура при смене
    // продавца / покупателя) и аудита (отметку об изменении ставит процедура).
    private static readonly string[] ContractAllFields =
    {
        "DocumentType_Id", "contract_RootId", "contract_PreviousId",
        "contract_SellerId", "contract_SellerName", "contract_SellerSignId",
        "contract_BuyerId", "contract_BuyerName", "contract_BuyerSignId",
        "contract_ShipperId", "contract_ShipperName", "contract_ConsigneeId", "contract_ConsigneeName",
        "Initiator_Id", "Initiator_Name", "Executor_Id", "Executor_Name",
        "contract_Date", "contract_ExpirationDate", "contract_Number", "contract_Name", "contract_DocName",
        "CurrencyId", "CurrencyPaymentId", "Amount", "SumVat", "Sum", "IsVat", "VatPrc",
        "contract_data", "SDid", "ProjectTypes", "TemplDoc_Id", "Comment", "Contract_SignPlaceId"
    };

    /// <summary>
    /// Полное изменение контракта (Contract_Update со всеми полями, кроме расчётных счетов и аудита).
    /// Возвращает контракт, перечитанный из БД.
    /// </summary>
    public async Task<Contract> UpdateContractAsync(Contract contract, UserData user)
    {
        try
        {
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();
            await CallContractUpdateAsync(conn, contract, ContractAllFields, user);
            return await ReadContractAsync(conn, contract.Id) ?? contract;
        }
        catch (Exception ex)
        {
            _logger.LogError(ex, "Error in UpdateContractAsync: " + ex.Message);
            throw new Exception("Ошибка при обновлении контракта: " + ex.Message, ex);
        }
    }

    /// <summary>
    /// Изменение контракта по маске (Contract_Update). Маска — прежние имена колонок
    /// (contract_Number, contract_SellerId, Sum ...); пустая маска — все поля.
    /// Суммы принимаются, только пока у контракта нет строк. Возвращает контракт, перечитанный из БД.
    /// </summary>
    public async Task<Contract> UpdateContractAsync(ContractRequest request, UserData user)
    {
        try
        {
            var paths = request.FieldMask == null || request.FieldMask.Paths.Count == 0
                ? ContractAllFields.ToList()
                : request.FieldMask.Paths.Select(p => p.Trim()).Where(p => p != "").Distinct().ToList();

            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();
            await CallContractUpdateAsync(conn, request.Contract, paths, user);
            return await ReadContractAsync(conn, request.Contract.Id) ?? request.Contract;
        }
        catch (Exception ex)
        {
            _logger.LogError(ex, "Error in UpdateContractAsync: " + ex.Message);
            throw new Exception("Ошибка при обновлении контракта: " + ex.Message, ex);
        }
    }

    /// <summary>
    /// Создание контракта (Contract_Create): строка реестра в базовом статусе DRAFT + contracts.
    /// Расчётные счета — основные у продавца и покупателя, подписант — переданный или основной.
    /// Аудит — пользователь сервера. Возвращает контракт, перечитанный из БД.
    /// </summary>
    public async Task<Contract> CreateContractAsync(Contract contract, UserData user)
    {
        try
        {
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();

            using var cmd = new MySqlCommand("hubtrade.Contract_Create", conn);
            cmd.CommandType = CommandType.StoredProcedure;
            var p = cmd.Parameters;
            p.AddWithValue("p_type_id", contract.TypeContract?.Id ?? 0);
            AddContractFields(cmd, contract, withBankAccounts: false);
            AddUser(cmd, user);
            var pId = new MySqlParameter("p_id", MySqlDbType.Int32) { Direction = ParameterDirection.Output };
            p.Add(pId);
            await cmd.ExecuteNonQueryAsync();
            int id = Convert.ToInt32(pId.Value);

            return await ReadContractAsync(conn, id) ?? contract;
        }
        catch (Exception ex)
        {
            _logger.LogError(ex, "Error in CreateContractAsync: " + ex.Message);
            throw new Exception("Ошибка при создании нового контракта: " + ex.Message, ex);
        }
    }

    private static async Task CallContractUpdateAsync(MySqlConnection conn, Contract contract, IEnumerable<string> mask, UserData user)
    {
        if (contract.Id <= 0)
            throw new ArgumentException("Не указан контракт");

        using var cmd = new MySqlCommand("hubtrade.Contract_Update", conn);
        cmd.CommandType = CommandType.StoredProcedure;
        var p = cmd.Parameters;
        p.AddWithValue("p_id", contract.Id);
        p.AddWithValue("p_mask", string.Join(",", mask));
        p.AddWithValue("p_type_id", contract.TypeContract?.Id ?? 0);
        AddContractFields(cmd, contract, withBankAccounts: true);
        AddUser(cmd, user);
        await cmd.ExecuteNonQueryAsync();
    }

    // Поля контракта — параметры Contract_Create / Contract_Update (кроме p_id, p_mask, p_type_id и пользователя)
    private static void AddContractFields(MySqlCommand cmd, Contract c, bool withBankAccounts)
    {
        var p = cmd.Parameters;
        p.AddWithValue("p_root_id", DbNullIfZero(c.RootId ?? 0));
        p.AddWithValue("p_previous_id", DbNullIfZero(c.PreviousId ?? 0));
        p.AddWithValue("p_seller_id", DbNullIfZero(c.Seller?.Id ?? 0));
        p.AddWithValue("p_seller_name", DbNullIfEmpty(c.Seller?.Name));
        p.AddWithValue("p_seller_sign_id", DbNullIfZero(c.Seller?.Entity?.Signatory?.Id ?? 0));
        p.AddWithValue("p_buyer_id", DbNullIfZero(c.Buyer?.Id ?? 0));
        p.AddWithValue("p_buyer_name", DbNullIfEmpty(c.Buyer?.Name));
        p.AddWithValue("p_buyer_sign_id", DbNullIfZero(c.Buyer?.Entity?.Signatory?.Id ?? 0));
        if (withBankAccounts)
        {
            p.AddWithValue("p_seller_baccount_id", DbNullIfZero(c.BankAccountSeller?.Id ?? 0));
            p.AddWithValue("p_buyer_baccount_id", DbNullIfZero(c.BankAccountBuyer?.Id ?? 0));
        }
        p.AddWithValue("p_shipper_id", DbNullIfZero(c.Shipper?.Id ?? 0));
        p.AddWithValue("p_shipper_name", DbNullIfEmpty(c.Shipper?.Name));
        p.AddWithValue("p_consignee_id", DbNullIfZero(c.Consignee?.Id ?? 0));
        p.AddWithValue("p_consignee_name", DbNullIfEmpty(c.Consignee?.Name));
        p.AddWithValue("p_initiator_id", DbNullIfZero(c.Initiator?.Id ?? 0));
        p.AddWithValue("p_initiator_name", DbNullIfEmpty(c.Initiator?.Name));
        p.AddWithValue("p_executor_id", DbNullIfZero(c.Executor?.Id ?? 0));
        p.AddWithValue("p_executor_name", DbNullIfEmpty(c.Executor?.Name));
        p.AddWithValue("p_date", c.Date == null ? DBNull.Value : c.Date.ToDateTime().ToLocalTime().Date);
        p.AddWithValue("p_expiration_date", c.ExpirationDate == null ? DBNull.Value : c.ExpirationDate.ToDateTime().ToLocalTime().Date);
        p.AddWithValue("p_number", DbNullIfEmpty(c.Number));
        p.AddWithValue("p_name", DbNullIfEmpty(c.Name));
        p.AddWithValue("p_doc_name", DbNullIfEmpty(c.DocName));
        p.AddWithValue("p_currency_id", DbNullIfZero(c.Currency?.Id ?? 0));
        p.AddWithValue("p_currency_pay_id", DbNullIfZero(c.CurrencyPayment?.Id ?? 0));
        p.AddWithValue("p_amount", c.Amount == null ? DBNull.Value : MyConvert.ToDecimal(c.Amount));
        p.AddWithValue("p_sum_vat", c.SumVat == null ? DBNull.Value : MyConvert.ToDecimal(c.SumVat));
        p.AddWithValue("p_sum", c.Sum == null ? DBNull.Value : MyConvert.ToDecimal(c.Sum));
        p.AddWithValue("p_is_vat", c.IsVat ? 1 : 0);
        p.AddWithValue("p_vat_prc", c.VatPrc == null ? DBNull.Value : MyConvert.ToDecimal(c.VatPrc));
        p.AddWithValue("p_data", c.Data == null ? DBNull.Value : c.Data.ToString());       // JSON как строка
        p.AddWithValue("p_sd_id", DbNullIfZero(c.Department?.Id ?? 0));
        p.AddWithValue("p_project_types", c.ProjectType.ToString());
        p.AddWithValue("p_templdoc_id", c.TempldocId == 0 ? DBNull.Value : (int)c.TempldocId);
        p.AddWithValue("p_comment", DbNullIfEmpty(c.Comment));
        p.AddWithValue("p_sign_place_id", DbNullIfZero(c.PlaceSigned?.Id ?? 0));
    }

    private async Task<Contract?> ReadContractAsync(MySqlConnection conn, int id)
    {
        using var cmd = conn.CreateCommand();
        cmd.CommandText = ContractSelect;
        cmd.Parameters.AddWithValue("@Id", id);
        using var rdr = await cmd.ExecuteReaderAsync();
        return await rdr.ReadAsync() ? FillContract(rdr) : null;
    }

    private static void AddUser(MySqlCommand cmd, UserData user) => DocStatusProcedures.AddUser(cmd, user);

    private static object DbNullIfZero(int value) => value == 0 ? DBNull.Value : value;

    private static object DbNullIfEmpty(string? value) => string.IsNullOrWhiteSpace(value) ? DBNull.Value : value;

    public async Task<List<NodeContract>> GetTreeNodesAsync(ListContractsRequest request)
    {
        try
        {
            DateTime dateStart = request.StartDate == null ? DateTime.MinValue : request.StartDate.ToDateTime().ToLocalTime();
            DateTime dateEnd = request.EndDate == null ? DateTime.MaxValue : request.EndDate.ToDateTime().ToLocalTime();
            Contragent buyer = request.Buyer;
            Contragent seller = request.Seller;
            int stateFrom = request.StateFrom;
            int stateTo = request.StateTo;
            bool withAdd = request.WithAdd;


            List<NodeContract> nodes = new List<NodeContract>();
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();
            using (MySqlCommand cmd = new MySqlCommand("hubtrade.Contract_Tree_Get", conn))
            {
                cmd.CommandType = CommandType.StoredProcedure;

                cmd.Parameters.AddWithValue("_Start", dateStart);
                cmd.Parameters.AddWithValue("_End", dateEnd);
                cmd.Parameters.AddWithValue("_WithAgreement", withAdd);

                cmd.Parameters.AddWithValue("_BuyerId", buyer?.Id);
                cmd.Parameters.AddWithValue("_SellerId", seller?.Id);

                using var rdr = await cmd.ExecuteReaderAsync();

                while (await rdr.ReadAsync())
                    nodes.Add(FillNodeContract(rdr));
            }

            await FillTreeStatusesAsync(conn, nodes);

            return nodes;
        }
        catch (Exception ex)
        {
            _logger.LogError(ex, "Error in GetTreeNodesAsync: " + ex.Message);
            throw;
        }
    }


    /// <summary>
    /// Удаление контрактов по списку одним вызовом hubtrade.Contract_Delete.
    /// Не удаляется контракт, на который ссылаются допсоглашения или другие документы.
    /// </summary>
    /// <returns>Не удалённые id.</returns>
    public async Task<List<int>> DeleteIdsContractAsync(DeleteIdsContractRequest request)
    {
        try
        {
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();
            var undeleted = await DeleteIdsProcedure.ExecuteAsync(conn, "hubtrade.Contract_Delete", request.Ids);
            return undeleted.Select(u => u.Id).ToList();
        }
        catch (Exception ex)
        {
            _logger.LogError(ex, "Error in DeleteIdsContractAsync: " + ex.Message);
            throw new Exception("Ошибка в DeleteIdsContractAsync: " + ex.Message);
        }
    }

    #endregion

    #region Методы  работы  со  строками 
    public async Task<List<Line>> GetListLinesAsync(ContractLineRequest request)
    {
        try
        {
            //var dict = new Dictionary<int, Contract>();
            List<Line> lines = new List<Line>();
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();
            using var cmd = conn.CreateCommand();
            cmd.CommandText = $@"
                                    SELECT 
                                        l.contractline_id line_id, l.contractline_order line_order, l.operation,l.contract_id,
                                        l.contractline_Name line_Name, l.rfr_MGoodGroupId line_product_id, l.UnitId line_Unit_Id, u.Short line_Unit_Name, 
                                        l.contractline_qty line_qty, l.contractline_price line_price, l.contractline_amount line_amount, 
                                        l.contractline_vat_prc line_vat_per, l.contractline_sumvat line_sum_vat, l.contractline_sum line_sum,
                                        1
                                    FROM hubtrade.contractlines l 
                                        LEFT JOIN global_db.rfr_units u ON u.UnitId = l.UnitId
                                        LEFT JOIN global_db.rfr_goods_tree g ON g.MGoodGroupId = l.rfr_MGoodGroupId
                                    WHERE 1=1
                                        and l.contract_id = {request.Id} 
                                        and (ifnull(@All,false) = true or l.operation != 'удалена')
                                    ORDER BY contractline_order";
            cmd.Parameters.AddWithValue("@All", request.All);

            using var rdr = await cmd.ExecuteReaderAsync();

            while (await rdr.ReadAsync())
                lines.Add(FillLine(rdr));

            return lines;
        }
        catch (Exception ex)
        {
            _logger.LogError(ex, "Error in GetListLinesAsync: " + ex.Message);
            throw;
        }
    }

    // Чтение одной строки контракта после записи
    private const string LineSelect = @"
        SELECT
            l.contractline_id line_id, l.contractline_order line_order, l.operation, l.contract_id, l.contractline_PreviousId line_previousid,
            l.contractline_Name line_Name, l.rfr_MGoodGroupId line_product_id, l.UnitId line_Unit_Id, u.Short line_Unit_Name,
            l.contractline_qty line_qty, l.contractline_price line_price, l.contractline_amount line_amount, l.IsVat IsVat,
            l.contractline_vat_prc line_vat_per, l.contractline_sumvat line_sum_vat, l.contractline_sum line_sum,
            l.comment, l.RoundForLine, l.Specification, l.Added_From,
            l.SupplierId, l.contractline_baseDiscount line_baseDiscount, l.DiscountAdditional,
            l.contractline_baseprice line_baseprice,
            l.create_at, l.create_by, l.create_userid
        FROM hubtrade.contractlines l
            LEFT JOIN global_db.rfr_units u ON u.UnitId = l.UnitId
        WHERE l.contractline_id = @Id";

    // Поля строки для ContractLine_Update — имена как в MappingLine (полное изменение — все)
    private static readonly string[] LineAllFields =
    {
        "previous_id", "operation", "product.id", "unit.id", "supplier.id", "name", "added_from", "order",
        "specification", "round_for_line", "qty", "base_discount", "discount_additional", "base_price",
        "price", "is_vat", "vat_prc", "comment"
    };

    /// <summary>
    /// Добавление строки контракта (ContractLine_Create). Суммы строки считает триггер,
    /// итоги контракта в реестре — процедура. Возвращает строку, перечитанную из БД.
    /// </summary>
    public async Task<Line> CreateContractLineAsync(CreateContractLineRequest request, UserData userData)
    {
        try
        {
            var line = request.Line;
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();

            using var cmd = new MySqlCommand("hubtrade.ContractLine_Create", conn);
            cmd.CommandType = CommandType.StoredProcedure;
            var p = cmd.Parameters;
            p.AddWithValue("p_contract_id", line.ContractId);
            p.AddWithValue("p_order", line.Order != 0 ? line.Order : line.Id);     // прежний клиент передаёт номер строки в Id
            AddLineFields(cmd, line);
            AddUser(cmd, userData);
            var pId = new MySqlParameter("p_id", MySqlDbType.Int32) { Direction = ParameterDirection.Output };
            p.Add(pId);
            await cmd.ExecuteNonQueryAsync();

            return await ReadLineAsync(conn, Convert.ToInt32(pId.Value)) ?? line;
        }
        catch (Exception ex)
        {
            _logger.LogError(ex, "Error in CreateContractLineAsync: " + ex.Message);
            throw;
        }
    }

    /// <summary>
    /// Изменение строки контракта по маске (ContractLine_Update); пустая маска — все поля.
    /// Суммы строки считает триггер, итоги контракта — процедура. Возвращает строку, перечитанную из БД.
    /// </summary>
    public async Task<Line> UpdateLineAsync(UpdateContractLineRequest request, UserData userData)
    {
        try
        {
            var line = request.Line;
            var paths = request.FieldMask == null || request.FieldMask.Paths.Count == 0
                ? LineAllFields.ToList()
                : request.FieldMask.Paths.Select(p => p.Trim().ToLowerInvariant()).Where(p => p != "").Distinct().ToList();

            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();

            await UpdateLineAsync(conn, null, line, paths, userData);

            return await ReadLineAsync(conn, line.Id) ?? line;
        }
        catch (Exception ex)
        {
            _logger.LogError(ex, "Error in UpdateLineAsync: " + ex.Message);
            throw new Exception("Ошибка при обновлении строки контракта: " + ex.Message, ex);
        }
    }

    private static async Task UpdateLineAsync(MySqlConnection conn, MySqlTransaction? tx, Line line, IEnumerable<string> paths, UserData userData)
    {
        using var cmd = new MySqlCommand("hubtrade.ContractLine_Update", conn, tx);
        cmd.CommandType = CommandType.StoredProcedure;
        var p = cmd.Parameters;
        p.AddWithValue("p_id", line.Id);
        p.AddWithValue("p_mask", string.Join(",", paths));
        p.AddWithValue("p_order", line.Order);
        AddLineFields(cmd, line);
        AddUser(cmd, userData);
        await cmd.ExecuteNonQueryAsync();
    }

    /// <summary>
    /// Массовое изменение: поля из маски (обязательна) у нескольких строк одного контракта, одной
    /// транзакцией — все или ни одной. Возвращает изменённые строки, перечитанные из БД.
    /// </summary>
    public async Task<List<Line>> UpdateLinesAsync(UpdateContractLinesRequest request, UserData userData)
    {
        if (request.ContractId <= 0) throw new ArgumentException("Не указан контракт");
        if (request.Lines.Count == 0) throw new ArgumentException("Не указаны строки контракта");
        List<string> paths = (request.FieldMask?.Paths ?? Enumerable.Empty<string>())
            .Select(p => p.Trim().ToLowerInvariant()).Where(p => p != "").Distinct().ToList();
        if (paths.Count == 0) throw new ArgumentException("Не указаны изменяемые поля строк");
        List<string> wrong = paths.Where(p => !LineAllFields.Contains(p)).ToList();
        if (wrong.Count > 0) throw new ArgumentException("Эти поля строки нельзя изменить: " + string.Join(", ", wrong));

        using var conn = new MySqlConnection(_connectionString);
        await conn.OpenAsync();
        using (var tx = await conn.BeginTransactionAsync())
        {
            try
            {
                var numbers = new Dictionary<int, int>();       // Id строки — номер в контракте
                using (var cmd = new MySqlCommand(
                    "SELECT contractline_id, IFNULL(contractline_order, 0) FROM hubtrade.contractlines WHERE contract_id = @Id", conn, tx))
                {
                    cmd.Parameters.AddWithValue("@Id", request.ContractId);
                    using var rdr = await cmd.ExecuteReaderAsync();
                    while (await rdr.ReadAsync())
                        numbers[Convert.ToInt32(rdr[0])] = Convert.ToInt32(rdr[1]);
                }

                foreach (Line line in request.Lines)
                {
                    if (!numbers.TryGetValue(line.Id, out int number))
                        throw new InvalidOperationException("Строка контракта не найдена: обновите контракт. Ни одна строка не изменена.");
                    try
                    {
                        await UpdateLineAsync(conn, tx, line, paths, userData);
                    }
                    catch (MySqlException ex)
                    {
                        throw new InvalidOperationException($"Строка № {number}: {ex.Message}. Ни одна строка не изменена.", ex);
                    }
                }
                await tx.CommitAsync();
            }
            catch
            {
                await tx.RollbackAsync();
                throw;
            }
        }

        var result = new List<Line>();
        foreach (Line line in request.Lines)
            if (await ReadLineAsync(conn, line.Id) is { } saved) result.Add(saved);
        return result;
    }

    /// <summary>
    /// Удаление строк контрактов по списку одним вызовом hubtrade.ContractLine_Delete;
    /// итоги контрактов пересчитываются.
    /// </summary>
    /// <returns>Не удалённые id.</returns>
    public async Task<List<int>> DeleteIdsContractLineAsync(DeleteIdsContractLineRequest request)
    {
        try
        {
            using var conn = new MySqlConnection(_connectionString);
            await conn.OpenAsync();
            var undeleted = await DeleteIdsProcedure.ExecuteAsync(conn, "hubtrade.ContractLine_Delete", request.Ids);
            return undeleted.Select(u => u.Id).ToList();
        }
        catch (Exception ex)
        {
            _logger.LogError(ex, "Error in DeleteIdsContractLineAsync: " + ex.Message);
            throw new Exception("Ошибка в DeleteIdsContractLineAsync: " + ex.Message);
        }
    }

    // Поля строки — параметры ContractLine_Create / ContractLine_Update (кроме p_id, p_mask, p_order, p_contract_id и пользователя)
    private static void AddLineFields(MySqlCommand cmd, Line l)
    {
        var p = cmd.Parameters;
        p.AddWithValue("p_operation", l.Operation ?? "");
        p.AddWithValue("p_name", DbNullIfEmpty(l.Name));
        p.AddWithValue("p_good_id", DbNullIfZero(l.Product?.Id ?? 0));
        p.AddWithValue("p_unit_id", DbNullIfZero(l.Unit?.Id ?? 0));
        p.AddWithValue("p_qty", l.Qty == null ? DBNull.Value : MyConvert.ToDecimal(l.Qty));
        p.AddWithValue("p_price", l.Price == null ? DBNull.Value : MyConvert.ToDecimal(l.Price));
        p.AddWithValue("p_is_vat", l.IsVat ? 1 : 0);
        p.AddWithValue("p_vat_prc", l.VatPrc == null ? DBNull.Value : MyConvert.ToDecimal(l.VatPrc));
        p.AddWithValue("p_comment", DbNullIfEmpty(l.Comment));
        p.AddWithValue("p_round", l.RoundForLine == null ? DBNull.Value : MyConvert.ToDecimal(l.RoundForLine));
        p.AddWithValue("p_specification", l.Specification == 0 ? 1 : l.Specification);
        p.AddWithValue("p_added_from", DbNullIfEmpty(l.AddedFrom));
        p.AddWithValue("p_supplier_id", (l.Supplier?.Id ?? 0) == 0 ? DBNull.Value : l.Supplier!.Id.ToString());
        p.AddWithValue("p_base_discount", l.BaseDiscount == null ? DBNull.Value : MyConvert.ToDecimal(l.BaseDiscount));
        p.AddWithValue("p_discount_add", l.DiscountAdditional == null ? DBNull.Value : MyConvert.ToDecimal(l.DiscountAdditional));
        p.AddWithValue("p_base_price", l.BasePrice == null ? DBNull.Value : MyConvert.ToDecimal(l.BasePrice));
        p.AddWithValue("p_previous_id", DbNullIfZero(l.PreviousId ?? 0));
    }

    private async Task<Line?> ReadLineAsync(MySqlConnection conn, int id)
    {
        using var cmd = conn.CreateCommand();
        cmd.CommandText = LineSelect;
        cmd.Parameters.AddWithValue("@Id", id);
        using var rdr = await cmd.ExecuteReaderAsync();
        return await rdr.ReadAsync() ? FillLine(rdr) : null;
    }

    #endregion

    #region внутренние методы   
    private Contract FillContract(DbDataReader rdr)
    {
        Contract contract = new Contract();
        contract.Id = rdr["contract_id"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["contract_id"]);
        contract.RootId = rdr["contract_rootid"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["contract_rootid"]);
        //contract.ParentId = rdr["contract_ParentId"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["contract_ParentId"]);
        contract.Seller = new Contragent()
        {
            Id = rdr["contract_sellerId"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["contract_sellerId"]),
            Name = rdr["contract_sellername"] == DBNull.Value ? "" : rdr["contract_sellername"].ToString() ?? ""
        };
        contract.Buyer = new Contragent()
        {
            Id = rdr["contract_buyerId"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["contract_buyerId"]),
            Name = rdr["contract_buyername"] == DBNull.Value ? "" : rdr["contract_buyername"].ToString() ?? ""
        };
        contract.Consignee = new Contragent()
        {
            Id = rdr["contract_consigneeId"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["contract_consigneeId"]),
            Name = rdr["contract_consigneename"] == DBNull.Value ? "" : rdr["contract_consigneename"].ToString() ?? ""
        };
        contract.Shipper = new Contragent()
        {
            Id = rdr["contract_shipperId"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["contract_shipperId"]),
            Name = rdr["contract_shippername"] == DBNull.Value ? "" : rdr["contract_shippername"].ToString() ?? ""
        };

        contract.Date = rdr["contract_date"] == DBNull.Value ? null : Convert.ToDateTime(rdr["contract_date"]).ToLocalTime().ToUniversalTime().ToTimestamp();
        contract.ExpirationDate = rdr["contract_ExpirationDate"] == DBNull.Value ? null : Convert.ToDateTime(rdr["contract_ExpirationDate"]).ToLocalTime().ToUniversalTime().ToTimestamp();
        contract.Number = rdr["contract_number"] == DBNull.Value ? "" : rdr["contract_number"].ToString() ?? "";

        contract.Currency = new Currency()
        {
            Id = rdr["currencyId"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["currencyId"]),
            Abbrev = rdr["Abbrev"] == DBNull.Value ? "" : rdr["Abbrev"].ToString() ?? ""
        };
        contract.Sum = rdr["Sum"] == DBNull.Value ? MyConvert.ToDecimalValue(0, 2) : MyConvert.ToDecimalValue(Convert.ToDecimal(rdr["Sum"]), 2);
        contract.Amount = rdr["Amount"] == DBNull.Value ? MyConvert.ToDecimalValue(0, 2) : MyConvert.ToDecimalValue(Convert.ToDecimal(rdr["Amount"]), 2);
        contract.SumVat = rdr["SumVat"] == DBNull.Value ? MyConvert.ToDecimalValue(0, 2) : MyConvert.ToDecimalValue(Convert.ToDecimal(rdr["SumVat"]), 2);
        contract.TypeContract = new DocumentType()
        {
            Id = rdr["DocumentType_Id"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["DocumentType_Id"]),
            Name = rdr["DocumentType_Name"] == DBNull.Value ? "" : rdr["DocumentType_Name"].ToString() ?? "",
            Code = rdr["DocumentType_Code"] == DBNull.Value ? "" : rdr["DocumentType_Code"].ToString() ?? "",
            Form = rdr["DocumentType_Form"] == DBNull.Value ? "" : rdr["DocumentType_Form"].ToString() ?? ""
        };
        // Исправление: преобразование строки JSON в Struct
        if (rdr["contract_data"] == DBNull.Value || string.IsNullOrWhiteSpace(rdr["contract_data"].ToString()))
        {
            contract.Data = new Google.Protobuf.WellKnownTypes.Struct();
        }
        else
        {
            contract.Data = Google.Protobuf.WellKnownTypes.Struct.Parser.ParseJson(rdr["contract_data"].ToString() ?? "");
        }

        contract.Initiator = new Manager() 
        { 
            Id = rdr["Initiator_Id"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["Initiator_Id"]),
            Name = rdr["Initiator_Name"] == DBNull.Value ? "" : rdr["Initiator_Name"].ToString()
        };
        contract.Executor = new Manager()
        {
            Id = rdr["Executor_Id"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["Executor_Id"]),
            Name = rdr["Executor_Name"] == DBNull.Value ? "" : rdr["Executor_Name"].ToString()
        };

        contract.ProjectType =
            rdr["ProjectTypes"].ToString() == ProjectTypes.Standart.ToString() ? ProjectTypes.Standart :
            rdr["ProjectTypes"].ToString() == ProjectTypes.Project.ToString() ? ProjectTypes.Project :
            rdr["ProjectTypes"].ToString() == ProjectTypes.Sale.ToString() ? ProjectTypes.Sale :
            ProjectTypes.Standart;


        contract.DocName = rdr["contract_DocName"] == DBNull.Value ? "" : rdr["contract_DocName"].ToString();

        // Статус (реестр документов, hubtrade.v_contracts)
        if (HasColumn(rdr, "DocumentStatus_Id") && rdr["DocumentStatus_Id"] != DBNull.Value)
        {
            contract.Status = new DocumentStatus()
            {
                Id = Convert.ToInt32(rdr["DocumentStatus_Id"]),
                DocumentTypeId = contract.TypeContract.Id,
                Code = rdr["Status_Code"] == DBNull.Value ? "" : rdr["Status_Code"].ToString() ?? "",
                Name = rdr["Status_Name"] == DBNull.Value ? "" : rdr["Status_Name"].ToString() ?? "",
                Short = rdr["Status_Short"] == DBNull.Value ? "" : rdr["Status_Short"].ToString() ?? ""
            };
            if (rdr["Status_Date"] != DBNull.Value)
                contract.StatusDate = Timestamp.FromDateTime(DateTime.SpecifyKind(Convert.ToDateTime(rdr["Status_Date"]), DateTimeKind.Local).ToUniversalTime());
        }


        var createAtObj = GetDateTime(rdr, "create_at");
        var updateAtObj = GetDateTime(rdr, "update_at");

        contract.Audit = new AuditInfo();
        var createBy = rdr["create_by"] == DBNull.Value ? "" : rdr["create_by"].ToString();
        if (!string.IsNullOrEmpty(createBy))
        {
            contract.Audit.CreateAt = createAtObj.ToUniversalTime().ToTimestamp();
            contract.Audit.CreateBy = createBy;
            contract.Audit.CreateUserid = rdr["create_userid"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["create_userid"]);
        }

        var updateBy = rdr["update_by"] == DBNull.Value ? "" : rdr["update_by"].ToString();
        if (!string.IsNullOrEmpty(updateBy))
        {
            contract.Audit.UpdateAt = updateAtObj < createAtObj ? createAtObj.ToUniversalTime().ToTimestamp() : updateAtObj.ToUniversalTime().ToTimestamp();
            contract.Audit.UpdateBy = updateBy;
            contract.Audit.UpdateUserid = rdr["update_userid"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["update_userid"]);
        }


        return contract;
    }

    private Line FillLine(DbDataReader rdr)
    {
        bool t = HasColumn(rdr, "comment");

        Line line = new Line();

        line.Id = rdr["line_id"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["line_id"]);
        line.Order = rdr["line_order"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["line_order"]);
        line.ContractId = rdr["contract_id"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["contract_id"]);
        line.Product = new Product()
        {
            Id = rdr["line_product_id"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["line_product_id"])
        };
        line.Name = rdr["line_name"] == DBNull.Value ? "" : Convert.ToString(rdr["line_name"]);
        line.Unit = new Unit()
        {
            Id = rdr["line_unit_id"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["line_unit_id"]),
            Short = rdr["line_Unit_Name"] == DBNull.Value ? "" : Convert.ToString(rdr["line_Unit_Name"])
        };
        line.Qty = rdr["line_qty"] == DBNull.Value ? MyConvert.ToDecimalValue(0, 2) : MyConvert.ToDecimalValue(Convert.ToDecimal(rdr["line_qty"]), 2);
        line.Price = rdr["line_price"] == DBNull.Value ? MyConvert.ToDecimalValue(0, 2) : MyConvert.ToDecimalValue(Convert.ToDecimal(rdr["line_price"]), 2);
        line.Amount = rdr["line_amount"] == DBNull.Value ? MyConvert.ToDecimalValue(0, 2) : MyConvert.ToDecimalValue(Convert.ToDecimal(rdr["line_amount"]), 2);
        line.VatPrc = rdr["line_vat_per"] == DBNull.Value ? MyConvert.ToDecimalValue(0, 2) : MyConvert.ToDecimalValue(Convert.ToDecimal(rdr["line_vat_per"]), 2);
        line.SumVat = rdr["line_sum_vat"] == DBNull.Value ? MyConvert.ToDecimalValue(0, 2) : MyConvert.ToDecimalValue(Convert.ToDecimal(rdr["line_sum_vat"]), 2);
        line.Sum = rdr["line_sum"] == DBNull.Value ? MyConvert.ToDecimalValue(0, 2) : MyConvert.ToDecimalValue(Convert.ToDecimal(rdr["line_sum"]), 2);
        if (HasColumn(rdr, "operation"))
            line.Operation = rdr["operation"] == DBNull.Value ? "" : rdr["operation"].ToString();
        if (HasColumn(rdr, "Comment"))
            line.Comment = rdr["comment"] == DBNull.Value ? "" : rdr["comment"].ToString();
        if (HasColumn(rdr, "line_previousid"))
            line.PreviousId = rdr["line_previousid"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["line_previousid"]);
        if (HasColumn(rdr, "create_at") && HasColumn(rdr, "create_by") && HasColumn(rdr, "create_userid"))
            line.Audit = new AuditInfo()
            {
                CreateAt = rdr["create_at"] == DBNull.Value ? DateTime.MinValue.ToUniversalTime().ToTimestamp() : DateTime.SpecifyKind(Convert.ToDateTime(rdr["create_at"]), DateTimeKind.Local).ToUniversalTime().ToTimestamp(),
                CreateBy = rdr["create_by"] == DBNull.Value ? "" : rdr["create_by"].ToString(),
                CreateUserid = rdr["create_userid"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["create_userid"])
            };
        if (HasColumn(rdr, "line_baseDiscount"))
            line.BaseDiscount = rdr["line_baseDiscount"] == DBNull.Value ? MyConvert.ToDecimalValue(0, 2) : MyConvert.ToDecimalValue(Convert.ToDecimal(rdr["line_baseDiscount"]), 2);
        if (HasColumn(rdr, "DiscountAdditional"))
            line.DiscountAdditional = rdr["DiscountAdditional"] == DBNull.Value ? MyConvert.ToDecimalValue(0, 2) : MyConvert.ToDecimalValue(Convert.ToDecimal(rdr["DiscountAdditional"]), 2);
        if (HasColumn(rdr, "line_baseprice"))
            line.BasePrice = rdr["line_baseprice"] == DBNull.Value ? MyConvert.ToDecimalValue(0, 2) : MyConvert.ToDecimalValue(Convert.ToDecimal(rdr["line_baseprice"]), 2);
        if (HasColumn(rdr, "IsVat"))
            line.IsVat = rdr["IsVat"] == DBNull.Value ? false : Convert.ToBoolean(rdr["IsVat"]);
        if (HasColumn(rdr, "line_Unit_Name"))
            line.Unit.Short = rdr["line_Unit_Name"] == DBNull.Value ? "" : Convert.ToString(rdr["line_Unit_Name"]);
        if (HasColumn(rdr, "line_Unit_Code"))
            line.Unit.Code = rdr["line_Unit_Code"] == DBNull.Value ? "" : Convert.ToString(rdr["line_Unit_Code"]); // ??????
        if  (HasColumn(rdr, "RoundForLine"))
            line.RoundForLine = rdr["RoundForLine"] == DBNull.Value ? MyConvert.ToDecimalValue(0) : MyConvert.ToDecimalValue(Convert.ToDecimal(rdr["RoundForLine"]));
        if (HasColumn(rdr, "Specification"))
            line.Specification = rdr["Specification"] == DBNull.Value ? 1 : Convert.ToInt32(rdr["Specification"]);
        if (HasColumn(rdr, "Added_From"))
            line.AddedFrom = rdr["Added_From"] == DBNull.Value ? "" : rdr["Added_From"].ToString();
        if (HasColumn(rdr, "SupplierId"))
            line.Supplier = new Contragent() { Id = rdr["SupplierId"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["SupplierId"]) };

        return line;
    }

    /// <summary>
    /// Статусы узлов дерева: Contract_Tree_Get статус не возвращает, поэтому он дочитывается
    /// одним запросом из hubtrade.v_contracts по Id контрактов дерева.
    /// </summary>
    private static async Task FillTreeStatusesAsync(MySqlConnection conn, List<NodeContract> nodes)
    {
        List<int> ids = nodes.Select(n => n.Contract?.Id ?? 0).Where(id => id > 0).Distinct().ToList();
        if (ids.Count == 0) return;

        var statuses = new Dictionary<int, (DocumentStatus Status, Timestamp? Date)>();
        string sql = "SELECT contract_id, DocumentStatus_Id, Status_Code, Status_Name, Status_Short, Status_Date " +
                     "FROM hubtrade.v_contracts WHERE FIND_IN_SET(contract_id, @ids)";
        using (MySqlCommand cmd = new MySqlCommand(sql, conn))
        {
            cmd.Parameters.AddWithValue("@ids", string.Join(",", ids));
            using var rdr = await cmd.ExecuteReaderAsync();
            while (await rdr.ReadAsync())
            {
                if (rdr["DocumentStatus_Id"] == DBNull.Value) continue;
                var status = new DocumentStatus()
                {
                    Id = Convert.ToInt32(rdr["DocumentStatus_Id"]),
                    Code = rdr["Status_Code"] == DBNull.Value ? "" : rdr["Status_Code"].ToString() ?? "",
                    Name = rdr["Status_Name"] == DBNull.Value ? "" : rdr["Status_Name"].ToString() ?? "",
                    Short = rdr["Status_Short"] == DBNull.Value ? "" : rdr["Status_Short"].ToString() ?? ""
                };
                Timestamp? date = rdr["Status_Date"] == DBNull.Value ? null
                    : Timestamp.FromDateTime(DateTime.SpecifyKind(Convert.ToDateTime(rdr["Status_Date"]), DateTimeKind.Local).ToUniversalTime());
                statuses[Convert.ToInt32(rdr["contract_id"])] = (status, date);
            }
        }

        foreach (NodeContract node in nodes)
        {
            if (node.Contract == null || !statuses.TryGetValue(node.Contract.Id, out var s)) continue;
            node.Contract.Status = s.Status.Clone();
            node.Contract.Status.DocumentTypeId = node.Contract.TypeContract?.Id ?? 0;
            if (s.Date != null) node.Contract.StatusDate = s.Date;
        }
    }

    private NodeContract FillNodeContract(DbDataReader rdr)
    {
        NodeContract nodeContract = new NodeContract();

        nodeContract.NodeId = rdr["node_id"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["node_id"]);
        nodeContract.ParentNodeId = rdr["parent_node_id"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["parent_node_id"]);
        nodeContract.TreeLevel = rdr["Tree_Level"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["Tree_Level"]);
        nodeContract.NodeType = rdr["node_type"] == DBNull.Value ? "" : rdr["node_type"].ToString();
        nodeContract.Contract = new Contract();
        nodeContract.Contract.Id = rdr["contract_id"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["contract_id"]);
        nodeContract.Contract.RootId = rdr["contract_rootid"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["contract_rootid"]);
        nodeContract.Contract.Date = rdr["contract_date"] == DBNull.Value ? DateTime.MinValue.ToUniversalTime().ToTimestamp() : Convert.ToDateTime(rdr["contract_date"]).ToLocalTime().ToUniversalTime().ToTimestamp();
        nodeContract.Contract.Number = rdr["contract_number"] == DBNull.Value ? "" : rdr["contract_number"].ToString();
        nodeContract.Contract.DocName = rdr["contract_DocName"] == DBNull.Value ? "" : rdr["contract_DocName"].ToString();
        nodeContract.Contract.Seller = new Contragent()
        {
            Id = rdr["contract_sellerId"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["contract_sellerId"]),
            Name = rdr["contract_sellername"] == DBNull.Value ? "" : rdr["contract_sellername"].ToString() ?? ""
        };
        nodeContract.Contract.Buyer = new Contragent()
        {
            Id = rdr["contract_buyerId"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["contract_buyerId"]),
            Name = rdr["contract_buyername"] == DBNull.Value ? "" : rdr["contract_buyername"].ToString() ?? ""
        };
        nodeContract.Contract.TypeContract = new DocumentType()
        {
            Id = rdr["DocumentType_Id"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["DocumentType_Id"]),
            Name = rdr["DocumentType_Name"] == DBNull.Value ? "" : rdr["DocumentType_Name"].ToString() ?? "",
            Code = rdr["DocumentType_Code"] == DBNull.Value ? "" : rdr["DocumentType_Code"].ToString() ?? "",
            Form = rdr["DocumentType_Form"] == DBNull.Value ? "" : rdr["DocumentType_Form"].ToString() ?? ""
        };
        nodeContract.Contract.Currency = new Currency()
        {
            Id = rdr["currencyId"] == DBNull.Value ? 0 : Convert.ToInt32(rdr["currencyId"]),
            Abbrev = rdr["Abbrev"] == DBNull.Value ? "" : rdr["Abbrev"].ToString() ?? ""
        };
        nodeContract.Contract.Sum = rdr["Sum"] == DBNull.Value ? MyConvert.ToDecimalValue(0, 2) : MyConvert.ToDecimalValue(Convert.ToDecimal(rdr["Sum"]), 2);
        nodeContract.Contract.Amount = rdr["Amount"] == DBNull.Value ? MyConvert.ToDecimalValue(0, 2) : MyConvert.ToDecimalValue(Convert.ToDecimal(rdr["Amount"]), 2);
        nodeContract.Contract.SumVat = rdr["SumVat"] == DBNull.Value ? MyConvert.ToDecimalValue(0, 2) : MyConvert.ToDecimalValue(Convert.ToDecimal(rdr["SumVat"]), 2);
        nodeContract.Contract.ProjectType =
            rdr["ProjectTypes"].ToString() == ProjectTypes.Standart.ToString() ? ProjectTypes.Standart :
            rdr["ProjectTypes"].ToString() == ProjectTypes.Project.ToString() ? ProjectTypes.Project :
            rdr["ProjectTypes"].ToString() == ProjectTypes.Sale.ToString() ? ProjectTypes.Sale :
            ProjectTypes.Standart;

        /*
		root_date,
		sort_id,
		sort_date,
		path,
		original_level,
        */
        /*
		IsContract,
		contract_consigneeId, 
		contract_consigneeName,
		contract_shipperId, 
		contract_shipperName,
		contract_data, 
		ProjectTypes,
		Contract_State
        */
        return nodeContract;
    }

    private bool HasColumn(DbDataReader reader, string columnName)
    {
        bool result = true;
        try
        {
            int i = reader.GetOrdinal(columnName);
            result = true;
        } catch
        {
            result = false;
        }

        return result;
    }

    private DateTime GetDateTime(DbDataReader rdr, string field)
    {
        DateTime result = DateTime.UnixEpoch;
        int createAtIndex = rdr.GetOrdinal(field);

        MySqlDataReader mySqlRdr = (MySqlDataReader)rdr;
        if (mySqlRdr[createAtIndex] != DBNull.Value)
        {
            var mySqlDt = mySqlRdr.GetMySqlDateTime(createAtIndex);
            if (mySqlDt.IsValidDateTime)
                result = mySqlRdr.GetDateTime(field);
        }
        return result;
    }
    private DateTime SetDateTime(Timestamp value)
    {
        DateTime result;
        Timestamp min = Timestamp.FromDateTime(DateTime.UnixEpoch);
        result = value <= min ? min.ToDateTime().ToLocalTime() : value.ToDateTime().ToLocalTime();

        return result;
    }

    #endregion

}
