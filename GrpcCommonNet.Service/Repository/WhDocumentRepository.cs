using Google.Protobuf.WellKnownTypes;
using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.WhDocument;
using GrpcCommonNet.Proto.Utils;
using GrpcCommonNet.Service.Models;
using MySql.Data.MySqlClient;
using System.Data;
using System.Data.Common;
using System.Text;
using ContractModel = GrpcCommonNet.Library.Contract.Contract;
using WhDocumentModel = GrpcCommonNet.Library.Common.WhDocument;

namespace GrpcCommonNet.Service.Repository
{
    /// <summary>
    /// Складские документы: реестр (hubtrade.doc_registry) + wh_documents, wh_document_lines;
    /// чтение — через представление hubtrade.v_wh_documents (прежние имена колонок).
    /// Заявка и ордер — один документ; ордер — представление (documenttypes.Base_Type_Id),
    /// выданное при подтверждении заявки (doc_views).
    /// Статусы: общие процедуры реестра Doc_GetStatus / Doc_SetStatus / Doc_RevertStatus (DocStatusProcedures).
    /// Чтение — SQL в репозитории; запись — процедуры Sql/WhDocuments/WhDoc_*.
    /// Создание и изменение идут одной транзакцией: заголовок, затем каждая строка.
    /// После записи документ перечитывается из БД: его могут изменить процедуры и триггеры.
    /// Нарушения правил приходят исключением с текстом из БД.
    /// </summary>
    public class WhDocumentRepository
    {
        // Поля заголовка, которые меняет WhDoc_Update (имена как в proto WhDocument)
        private static readonly HashSet<string> HeaderFields = new()
        {
            "number", "date", "date_plan", "reserve_days", "contragent_from", "contragent_to", "via_contragent",
            "location_from", "location_to", "is_own_transfer", "contract", "request",
            "basis", "currency", "comment"
        };
        private const string LinesField = "lines";

        // Фактическая дата исполнения: пишется отдельной процедурой (WhDoc_SetDateFact) — до исполнения, а не в черновике
        private const string DateFactField = "date_fact";

        // Поля строки, которые меняет WhDocLine_Update (имена как в proto WhDocumentLine)
        private static readonly HashSet<string> LineFields = new()
        {
            "order", "name", "quantity", "price", "amount", "vat_prc", "sum_vat", "sum", "comment",
            "place_from", "place_to"        // места хранения: одни их можно менять и после DRAFT (до исполнения)
        };

        private readonly string _connectionString;
        private readonly ILogger<WhDocumentRepository> _logger;

        public WhDocumentRepository(ILogger<WhDocumentRepository> logger, IConfiguration configuration)
        {
            _logger = logger;
            _connectionString = configuration.GetConnectionString("MySql") ?? "";
        }

        #region чтение

        /// <summary>
        /// Список документов: заголовки и итоги по строкам, без строк.
        /// Отбор по ветке типов (type_code и все подчинённые типы), датам, контрагентам,
        /// местам (с вложенными), вхождению номера, статусу и id документа. Пустые значения — без отбора.
        /// Документ базового типа, у которого в ветке есть выданный ордер (doc_views), даёт в списке две строки:
        ///   строку документа (тип документа) и строку ордера: view = представление,
        ///   номер и дата — ордера (номер документа + «_O», дата выдачи), наименования статусов представления.
        ///   Порядок (ListOrder): дата статуса, дата документа, номер — от новых к старым; ордер — сразу после своей заявки.
        /// type_code — само представление: только строки ордеров. Ответ: View — тип списка, если это представление.
        /// Только документы, на которые у пользователя есть просмотр: по складам и организациям его субъектов
        /// (у строки ордера — права на тип ордера). Типы, не описанные в объектах прав, не ограничены.
        /// </summary>
        public async Task<(List<WhDocumentModel> Documents, DocumentType? View)> GetListAsync(WhDocumentFilterRequest filter, UserData user)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();

                DocumentType? listType = string.IsNullOrWhiteSpace(filter.TypeCode)
                    ? null
                    : await ReadTypeAsync(conn, filter.TypeCode.Trim());
                DocumentType? listView = listType != null && listType.BaseTypeId > 0 ? listType : null;
                Dictionary<int, DocumentType> views = await ReadViewTypesAsync(conn);

                using var cmd = conn.CreateCommand();
                var ctes = new List<string>();
                var where = new StringBuilder(" WHERE 1 = 1");

                // Типы списка: ветка type_code или все типы
                if (!string.IsNullOrWhiteSpace(filter.TypeCode))
                {
                    ctes.Add(@"type_branch AS (
                        SELECT t.DocumentType_Id AS id FROM hubtrade.documenttypes t WHERE t.DocumentType_Code = @TypeCode
                        UNION
                        SELECT t.DocumentType_Id FROM hubtrade.documenttypes t JOIN type_branch b ON t.ParentId = b.id)");
                    cmd.Parameters.AddWithValue("@TypeCode", filter.TypeCode.Trim());
                }
                else
                {
                    ctes.Add("type_branch AS (SELECT t.DocumentType_Id AS id FROM hubtrade.documenttypes t)");
                }

                // Строки списка: складские документы типов ветки + выданные ордера (doc_views) представлений из ветки
                ctes.Add(@"list_rows AS (
                        SELECT r.Doc_Id AS Row_Doc_Id, 0 AS Row_View_Id,
                               CAST(r.Doc_Date AS DATETIME) AS Row_Date, CAST(NULL AS CHAR(255)) AS Row_Num
                          FROM hubtrade.doc_registry r
                          JOIN hubtrade.wh_documents w ON w.WhDocument_Id = r.Doc_Id
                         WHERE r.DocumentType_Id IN (SELECT id FROM type_branch)
                        UNION ALL
                        SELECT v.Doc_Id, v.View_Type_Id, CAST(v.View_Date AS DATETIME), v.View_Number
                          FROM hubtrade.doc_views v
                          JOIN hubtrade.wh_documents w ON w.WhDocument_Id = v.Doc_Id
                         WHERE v.View_Type_Id IN (SELECT id FROM type_branch))");

                // Права: субъекты пользователя, которым виден тип строки, и документ их склада и организации
                ctes.Add(@"view_rights AS (
                        SELECT r.DocumentType_Id, r.Side, r.Is_Transfer, r.Location_Id, r.OurCompany_Id
                          FROM hubtrade.v_doc_type_rights r
                         WHERE r.User_Id = @RightsUserId AND r.Right_Value >= 10)");
                ctes.Add(@"free_types AS (
                        SELECT t.DocumentType_Id AS id FROM hubtrade.v_doc_type_objects t WHERE t.Right_Object_Id IS NULL)");
                where.Append(@" AND (IF(lr.Row_View_Id > 0, lr.Row_View_Id, d.DocumentType_Id) IN (SELECT id FROM free_types)
                    OR EXISTS (SELECT 1 FROM view_rights vr
                                WHERE vr.DocumentType_Id = IF(lr.Row_View_Id > 0, lr.Row_View_Id, d.DocumentType_Id)
                                  AND hubtrade.IsDocInSubject(vr.Side, vr.Is_Transfer, vr.Location_Id, vr.OurCompany_Id,
                                        d.LocationFrom_Id, d.LocationTo_Id, d.ContragentFrom_Id, d.ContragentTo_Id) = 1))");
                cmd.Parameters.AddWithValue("@RightsUserId", int.TryParse(user.UserId, out int userId) ? userId : 0);

                if (filter.DocumentId > 0)
                {
                    where.Append(" AND d.WhDocument_Id = @DocumentId");
                    cmd.Parameters.AddWithValue("@DocumentId", filter.DocumentId);
                }
                if (filter.LocationFromId > 0)
                {
                    ctes.Add(LocationBranchCte("loc_from_branch", "@LocationFromId"));
                    where.Append(" AND d.LocationFrom_Id IN (SELECT id FROM loc_from_branch)");
                    cmd.Parameters.AddWithValue("@LocationFromId", filter.LocationFromId);
                }
                if (filter.LocationToId > 0)
                {
                    ctes.Add(LocationBranchCte("loc_to_branch", "@LocationToId"));
                    where.Append(" AND d.LocationTo_Id IN (SELECT id FROM loc_to_branch)");
                    cmd.Parameters.AddWithValue("@LocationToId", filter.LocationToId);
                }
                // Дата строки: у документа — дата документа, у ордера — дата подтверждения
                if (filter.DateFrom != null)
                {
                    where.Append(" AND DATE(lr.Row_Date) >= @DateFrom");
                    cmd.Parameters.AddWithValue("@DateFrom", ToLocalDate(filter.DateFrom));
                }
                if (filter.DateTo != null)
                {
                    where.Append(" AND DATE(lr.Row_Date) <= @DateTo");
                    cmd.Parameters.AddWithValue("@DateTo", ToLocalDate(filter.DateTo));
                }
                if (filter.ContragentFromId > 0)
                {
                    where.Append(" AND d.ContragentFrom_Id = @ContragentFromId");
                    cmd.Parameters.AddWithValue("@ContragentFromId", filter.ContragentFromId);
                }
                if (filter.ContragentToId > 0)
                {
                    where.Append(" AND d.ContragentTo_Id = @ContragentToId");
                    cmd.Parameters.AddWithValue("@ContragentToId", filter.ContragentToId);
                }
                if (!string.IsNullOrWhiteSpace(filter.Number))
                {
                    where.Append(" AND IF(lr.Row_View_Id > 0, lr.Row_Num, d.WhDocument_Number) LIKE CONCAT('%', @Number, '%')");
                    cmd.Parameters.AddWithValue("@Number", filter.Number.Trim());
                }
                if (!string.IsNullOrWhiteSpace(filter.StatusCode))
                {
                    where.Append(" AND d.Status_Code = @StatusCode");
                    cmd.Parameters.AddWithValue("@StatusCode", filter.StatusCode.Trim());
                }
                if (filter.StatusId > 0)
                {
                    where.Append(" AND d.DocumentStatus_Id = @StatusId");
                    cmd.Parameters.AddWithValue("@StatusId", filter.StatusId);
                }

                cmd.CommandText =
                    "WITH RECURSIVE " + string.Join(",\n", ctes) + "\n"
                    + ListSelect
                    + where
                    + ListOrder;

                var list = new List<WhDocumentModel>();
                using var rdr = await cmd.ExecuteReaderAsync();
                while (await rdr.ReadAsync())
                {
                    var d = FillDocument(rdr);
                    int rowViewId = GetInt(rdr, "Row_View_Id");
                    if (rowViewId > 0 && views.TryGetValue(rowViewId, out DocumentType? view))
                    {
                        d.View = view.Clone();
                        d.Number = GetString(rdr, "Row_Num");
                        d.Date = GetTimestamp(rdr, "Row_Date");
                    }
                    list.Add(d);
                }
                return (list, listView);
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in GetListAsync: " + ex.Message);
                throw;
            }
        }

        /// <summary>
        /// Порядок списка. Номер сравнивается как число (14/1 новее 5/1), затем часть после «/», затем как текст.
        /// Все поля — самого документа, поэтому заявка и её ордер стоят рядом.
        /// </summary>
        private const string ListOrder = @"
             ORDER BY d.Status_Date DESC,
                      d.WhDocument_Date DESC,
                      CAST(d.WhDocument_Number AS UNSIGNED) DESC,
                      CAST(SUBSTRING_INDEX(d.WhDocument_Number, '/', -1) AS UNSIGNED) DESC,
                      d.WhDocument_Number DESC,
                      d.WhDocument_Id DESC,
                      lr.Row_View_Id";

        /// <summary>Номер ордера: номер заявки + «_O» (присваивает Doc__SyncViews при выдаче ордера).</summary>
        public const string OrderNumberSuffix = "_O";

        /// <summary>Ордер-представления (типы с Base_Type_Id) по Id.</summary>
        private static async Task<Dictionary<int, DocumentType>> ReadViewTypesAsync(MySqlConnection conn)
        {
            using var cmd = conn.CreateCommand();
            cmd.CommandText = @"
                SELECT t.DocumentType_Id, t.DocumentType_Name, t.DocumentType_Code, t.DocumentType_Form, t.Base_Type_Id
                  FROM hubtrade.documenttypes t
                 WHERE t.Base_Type_Id IS NOT NULL";
            var views = new Dictionary<int, DocumentType>();
            using var rdr = await cmd.ExecuteReaderAsync();
            while (await rdr.ReadAsync())
            {
                var t = new DocumentType
                {
                    Id = GetInt(rdr, "DocumentType_Id"),
                    Name = GetString(rdr, "DocumentType_Name"),
                    Code = GetString(rdr, "DocumentType_Code"),
                    Form = GetString(rdr, "DocumentType_Form"),
                    BaseTypeId = GetInt(rdr, "Base_Type_Id")
                };
                views[t.Id] = t;
            }
            return views;
        }

        /// <summary>
        /// Один документ. Строки читаются, если маска пуста или содержит "lines".
        /// null — документа нет. Статус с историей — GetStatusAsync.
        /// </summary>
        public async Task<WhDocumentModel?> GetByIdAsync(int id, FieldMask? mask = null)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                return await ReadDocumentAsync(conn, id, mask);
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in GetByIdAsync: " + ex.Message);
                throw;
            }
        }

        #endregion

        #region запись

        /// <summary>
        /// Создание: заголовок (WhDoc_Create, статус DRAFT) и каждая строка (WhDocLine_Create)
        /// одной транзакцией. Возвращает документ, перечитанный из БД.
        /// </summary>
        public async Task<WhDocumentModel> CreateAsync(WhDocumentModel document, UserData user)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                using var tx = await conn.BeginTransactionAsync();

                int id;
                try
                {
                    id = await CreateHeaderAsync(conn, tx, document, user);
                    await CreateLinesAsync(conn, tx, id, document.Lines, user);
                    await tx.CommitAsync();
                }
                catch
                {
                    await tx.RollbackAsync();
                    throw;
                }

                return await ReadDocumentAsync(conn, id, null)
                    ?? throw new InvalidOperationException("Созданный документ не найден");
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in CreateAsync: " + ex.Message);
                throw;
            }
        }

        /// <summary>
        /// Изменение документа в статусе DRAFT одной транзакцией.
        /// Меняются поля заголовка из маски; "lines" в маске — строки заменяются целиком.
        /// Пустая маска — все поля заголовка и строки.
        /// Исключение — date_fact (только одно в маске): меняется в подтверждённом документе, до исполнения.
        /// Возвращает документ, перечитанный из БД.
        /// </summary>
        public async Task<WhDocumentModel> UpdateAsync(WhDocumentModel document, FieldMask? mask, UserData user)
        {
            try
            {
                if (document.Id <= 0)
                    throw new ArgumentException("Не указан документ");

                var paths = (mask?.Paths ?? Enumerable.Empty<string>())
                    .Select(p => p.Split('.')[0].Trim().ToLowerInvariant())
                    .Where(p => p != "")
                    .Distinct()
                    .ToList();

                var wrong = paths.Where(p => !HeaderFields.Contains(p) && p != LinesField && p != DateFactField).ToList();
                if (wrong.Count > 0)
                    throw new ArgumentException("Эти поля документа нельзя изменить: " + string.Join(", ", wrong));

                bool dateFact = paths.Contains(DateFactField);
                if (dateFact && paths.Count > 1)
                    throw new ArgumentException("Фактическая дата изменяется отдельно от других полей документа");

                bool all = paths.Count == 0;
                var headerMask = all ? HeaderFields.ToList() : paths.Where(HeaderFields.Contains).ToList();
                bool replaceLines = all || paths.Contains(LinesField);

                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                using var tx = await conn.BeginTransactionAsync();
                try
                {
                    if (dateFact)
                        await SetDateFactAsync(conn, tx, document, user);
                    else
                        await UpdateHeaderAsync(conn, tx, document, headerMask, user);
                    if (replaceLines)
                    {
                        await DeleteLinesAsync(conn, tx, document.Id);
                        await CreateLinesAsync(conn, tx, document.Id, document.Lines, user);
                    }
                    await tx.CommitAsync();
                }
                catch
                {
                    await tx.RollbackAsync();
                    throw;
                }

                return await ReadDocumentAsync(conn, document.Id, null)
                    ?? throw new InvalidOperationException("Документ не найден");
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in UpdateAsync: " + ex.Message);
                throw;
            }
        }

        /// <summary>
        /// Удаление по списку одним вызовом hubtrade.WhDoc_Delete.
        /// Удаляются только документы в статусе DRAFT, на которые не ссылаются другие документы.
        /// </summary>
        /// <returns>Не удалённые id (причина пока не передаётся).</returns>
        public async Task<List<UndeletedItem>> DeleteIdsAsync(IEnumerable<int> ids)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                return await DeleteIdsProcedure.ExecuteAsync(conn, "hubtrade.WhDoc_Delete", ids);
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in DeleteIdsAsync: " + ex.Message);
                throw;
            }
        }

        #endregion

        #region статусы

        /// <summary>
        /// Статус документа в представлении (Doc_GetStatus): текущий, история, переходы пользователя,
        /// статусы формы. viewTypeId = 0 — тип документа.
        /// </summary>
        public async Task<DocumentStatusInfo> GetStatusAsync(int id, int viewTypeId)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                return await DocStatusProcedures.ReadStatusInfoAsync(conn, id, viewTypeId);
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in GetStatusAsync: " + ex.Message);
                throw;
            }
        }

        /// <summary>
        /// Перевод в другой статус (Doc_SetStatus) одной транзакцией: проверки, запись, обработчик
        /// складского документа (ордера, перемещение). Возвращает статус, перечитанный из БД,
        /// и связанные документы.
        /// </summary>
        public async Task<DocumentStatusInfo> SetStatusAsync(SetStatusRequest request, UserData user)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                return await DocStatusProcedures.SetStatusAsync(conn, request, user);
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in SetStatusAsync: " + ex.Message);
                throw;
            }
        }

        /// <summary>
        /// Остатки по товарам за период: наличие и занятое на начало и конец (WhStock_Get, все склады складываются),
        /// приход и расход (WhStock_Turnover) с данными товара.
        /// dateFrom — начало периода включительно (null — с начала учёта); dateTo — конец (null или позже текущего — сейчас).
        /// onlyPresent — только товары с остатком, занятым или движением за период, иначе весь каталог.
        /// HasReserved = false — выбрано место хранения: занятое считается только по складу.
        /// ConfirmedAt — момент подтверждённых остатков (null — не подтверждались).
        /// byLocation — отдельная строка на каждый склад и место, где лежит товар; занятое — по складу в целом.
        /// Учитываются только склады, на которых у пользователя есть просмотр остатков.
        /// </summary>
        public async Task<(List<WhStockItem> Items, bool HasReserved, Timestamp? ConfirmedAt)> ListStockAsync(int locationId, string? nameCode, bool onlyPresent,
            Timestamp? dateFrom, Timestamp? dateTo, bool byLocation, UserData user)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();

                bool hasReserved = true;
                if (locationId > 0)
                {
                    using var cmd = conn.CreateCommand();
                    cmd.CommandText = "SELECT l.location_type FROM global_db.locations l WHERE l.location_id = @Id";
                    cmd.Parameters.AddWithValue("@Id", locationId);
                    object? type = await cmd.ExecuteScalarAsync();
                    if (type == null || type == DBNull.Value)
                        throw new InvalidOperationException("Склад или место хранения не найдены");
                    hasReserved = Convert.ToInt32(type) < 3;
                }

                Timestamp? confirmedAt;
                using (var cmd = conn.CreateCommand())
                {
                    cmd.CommandText = "SELECT MAX(BalanceReg_DateTime) FROM hubtrade.wh_balance_register";
                    confirmedAt = LocalToTimestamp(await cmd.ExecuteScalarAsync());
                }

                // Один момент конца периода для остатка и оборотов — по часам сервера БД
                DateTime to;
                using (var cmd = conn.CreateCommand())
                {
                    cmd.CommandText = "SELECT LEAST(CAST(IFNULL(@To, NOW()) AS DATETIME), NOW())";
                    cmd.Parameters.AddWithValue("@To", dateTo == null ? DBNull.Value : ToLocalDateTime(dateTo));
                    to = Convert.ToDateTime(await cmd.ExecuteScalarAsync());
                }

                string warehouses = string.Join(",", await AllowedWarehouses.ReadAsync(conn, user, StockRight, 10));

                // Остаток на начало — на последнюю секунду перед периодом; без начала периода он нулевой
                var begin = dateFrom == null ? new StockData()
                    : await ReadStockAsync(conn, locationId, ToLocalDateTime(dateFrom).AddSeconds(-1), warehouses);
                var end = await ReadStockAsync(conn, locationId, to, warehouses);

                var turnover = new Dictionary<(int Good, int Location), (decimal Income, decimal Outcome)>();
                using (var cmd = new MySqlCommand("hubtrade.WhStock_Turnover", conn))
                {
                    cmd.CommandType = CommandType.StoredProcedure;
                    cmd.Parameters.AddWithValue("p_location_id", locationId);
                    cmd.Parameters.AddWithValue("p_from", dateFrom == null ? DBNull.Value : ToLocalDateTime(dateFrom));
                    cmd.Parameters.AddWithValue("p_to", to);
                    cmd.Parameters.AddWithValue("p_warehouse_ids", warehouses);
                    cmd.Parameters.AddWithValue("p_by_location", byLocation ? 1 : 0);
                    using var rdr = await cmd.ExecuteReaderAsync();
                    while (await rdr.ReadAsync())
                        turnover[(GetInt(rdr, "MGoodGroupId"), GetInt(rdr, "Location_Id"))] = (GetDecimal(rdr, "Income_Qty"), GetDecimal(rdr, "Outcome_Qty"));
                }

                // Где лежит или двигался товар: строки при byLocation
                var places = new Dictionary<int, StockPlace>();
                ILookup<int, int>? locations = null;
                if (byLocation)
                {
                    var nodes = begin.Nodes.Concat(end.Nodes).Where(n => n.Value != 0).Select(n => n.Key).Union(turnover.Keys).ToHashSet();
                    places = await ReadPlacesAsync(conn, nodes.Select(n => n.Location)
                        .Concat(begin.Houses.Keys.Concat(end.Houses.Keys).Select(h => h.Warehouse)).Distinct());
                    // Товар на складе занят, но его там нет — строка самого склада
                    var shownHouses = nodes.Select(n => (n.Good, places.GetValueOrDefault(n.Location)?.WarehouseId ?? 0)).ToHashSet();
                    nodes.UnionWith(begin.Houses.Concat(end.Houses)
                        .Where(h => h.Value.Reserved != 0 && !shownHouses.Contains((h.Key.Good, h.Key.Warehouse))).Select(h => h.Key));
                    locations = nodes
                        .OrderBy(n => places.GetValueOrDefault(n.Location)?.WarehouseName).ThenBy(n => places.GetValueOrDefault(n.Location)?.PlaceName)
                        .ToLookup(n => n.Good, n => n.Location);
                }

                var items = new List<WhStockItem>();
                List<int> present = begin.Houses.Concat(end.Houses)
                    .Where(s => s.Value.Stock != 0 || s.Value.Reserved != 0).Select(s => s.Key.Good)
                    .Union(turnover.Keys.Select(k => k.Good))
                    .Union(locations?.Select(l => l.Key) ?? Enumerable.Empty<int>())
                    .ToList();
                if (onlyPresent && present.Count == 0) return (items, hasReserved, confirmedAt);

                string filter = present.Count == 0 ? "FALSE" : $"P.MGoodGroupId IN ({string.Join(",", present)})";
                if (!onlyPresent) filter = $"(P.IsGood = 1 OR P.IsWork = 1) AND P.IsService = 0 OR {filter}";
                using (var cmd = conn.CreateCommand())
                {
                    cmd.CommandText = $@"
                        SELECT P.MGoodGroupId, P.MCode, P.Name, P.ParentId, P.ProducerGoodCode, P.UnitId, u.Rem AS Unit_Name
                          FROM global_db.rfr_goods_tree P
                          LEFT JOIN global_db.rfr_units u ON u.UnitId = P.UnitId
                         WHERE ({filter})
                           AND (@Name = '' OR P.MCode LIKE CONCAT('%', @Name, '%') OR P.Name LIKE CONCAT('%', @Name, '%'))
                         ORDER BY P.ParentMCodes, P.Name";
                    cmd.Parameters.AddWithValue("@Name", nameCode?.Trim() ?? string.Empty);
                    using var rdr = await cmd.ExecuteReaderAsync();
                    while (await rdr.ReadAsync())
                    {
                        int good = GetInt(rdr, "MGoodGroupId");
                        List<int> where = locations?[good].ToList() ?? new List<int>();
                        if (where.Count == 0) where.Add(0);
                        foreach (int location in where)
                        {
                            var item = new WhStockItem
                            {
                                ProductId = good,
                                Name = GetString(rdr, "MCode"),
                                NameOur = GetString(rdr, "Name"),
                                ProducerCode = GetString(rdr, "ProducerGoodCode"),
                                Unit = GetString(rdr, "Unit_Name"),
                                UnitId = GetInt(rdr, "UnitId"),
                                ParentId = GetInt(rdr, "ParentId")
                            };
                            StockQty first, last;
                            if (location == 0)
                            {
                                first = begin.Total(good);
                                last = end.Total(good);
                            }
                            else
                            {
                                StockPlace? place = places.GetValueOrDefault(location);
                                item.LocationId = location;
                                item.LocationName = place?.PlaceName ?? string.Empty;
                                item.WarehouseId = place?.WarehouseId ?? 0;
                                item.WarehouseName = place?.WarehouseName ?? string.Empty;
                                StockQty house = begin.Houses.GetValueOrDefault((good, item.WarehouseId));
                                item.BeginWarehouseStockQty = Qty(house.Stock);
                                first = new StockQty(begin.Nodes.GetValueOrDefault((good, location)), house.Reserved);
                                house = end.Houses.GetValueOrDefault((good, item.WarehouseId));
                                item.WarehouseStockQty = Qty(house.Stock);
                                last = new StockQty(end.Nodes.GetValueOrDefault((good, location)), house.Reserved);
                            }
                            var moved = turnover.GetValueOrDefault((good, location));
                            item.BeginStockQty = Qty(first.Stock);
                            item.BeginReservedQty = Qty(first.Reserved);
                            item.IncomeQty = Qty(moved.Income);
                            item.OutcomeQty = Qty(moved.Outcome);
                            item.StockQty = Qty(last.Stock);
                            item.ReservedQty = Qty(last.Reserved);
                            items.Add(item);
                        }
                    }
                }
                return (items, hasReserved, confirmedAt);
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in ListStockAsync: " + ex.Message);
                throw;
            }
        }

        /// <summary>Перенос подтверждённых остатков всех складов на конец дня date (WhStock_Transfer).</summary>
        public async Task<TransferWhStockResponse> TransferStockAsync(Timestamp? date, UserData user)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                using var cmd = new MySqlCommand("hubtrade.WhStock_Transfer", conn) { CommandType = CommandType.StoredProcedure };
                cmd.Parameters.AddWithValue("p_date", date == null ? DBNull.Value : ToLocalDateTime(date).Date);
                DocStatusProcedures.AddUser(cmd, user);
                using var rdr = await cmd.ExecuteReaderAsync();
                if (!await rdr.ReadAsync()) throw new InvalidOperationException("Сервер не вернул результат переноса остатков");
                return new TransferWhStockResponse
                {
                    Result = new Result { Status = Status.Ok },
                    ConfirmedAt = LocalToTimestamp(rdr["Confirmed_At"]),
                    PreviousAt = LocalToTimestamp(rdr["Previous_At"]),
                    RowCount = GetInt(rdr, "Row_Count"),
                    NegativeCount = GetInt(rdr, "Negative_Count")
                };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in TransferStockAsync: " + ex.Message);
                throw;
            }
        }

        /// <summary>Местное время из БД; NULL — null.</summary>
        private static Timestamp? LocalToTimestamp(object? value) =>
            value == null || value == DBNull.Value ? null
                : Timestamp.FromDateTime(DateTime.SpecifyKind(Convert.ToDateTime(value), DateTimeKind.Local).ToUniversalTime());

        #region Остатки: чтение

        /// <summary>Объект прав формы «Остатки».</summary>
        private const string StockRight = "WhStock";

        private readonly record struct StockQty(decimal Stock, decimal Reserved);

        private sealed record StockPlace(int WarehouseId, string WarehouseName, string PlaceName);

        /// <summary>Остатки на момент: собственные по местам и по складам (с занятым).</summary>
        private sealed class StockData
        {
            public Dictionary<(int Good, int Location), decimal> Nodes { get; } = new();
            public Dictionary<(int Good, int Warehouse), StockQty> Houses { get; } = new();

            private Dictionary<int, StockQty>? totals;

            /// <summary>По всем складам вместе.</summary>
            public StockQty Total(int good)
            {
                totals ??= Houses.GroupBy(h => h.Key.Good)
                    .ToDictionary(g => g.Key, g => new StockQty(g.Sum(h => h.Value.Stock), g.Sum(h => h.Value.Reserved)));
                return totals.GetValueOrDefault(good);
            }
        }

        /// <summary>Количество для ответа; 0 — null.</summary>
        private static DecimalValue? Qty(decimal value) => value == 0 ? null : MyConvert.ToDecimalValue(value, 2);

        /// <summary>Наличие и занятое по товарам на момент (WhStock_Get). warehouses — доступные склады через запятую.</summary>
        private static async Task<StockData> ReadStockAsync(MySqlConnection conn, int locationId, DateTime moment, string warehouses)
        {
            var stock = new StockData();
            using var cmd = new MySqlCommand("hubtrade.WhStock_Get", conn) { CommandType = CommandType.StoredProcedure };
            cmd.Parameters.AddWithValue("p_location_id", locationId);
            cmd.Parameters.AddWithValue("p_good_id", 0);
            cmd.Parameters.AddWithValue("p_datetime", moment);
            cmd.Parameters.AddWithValue("p_warehouse_ids", warehouses);
            using var rdr = await cmd.ExecuteReaderAsync();
            while (await rdr.ReadAsync())                     // результат 1 — по складам
                stock.Houses[(GetInt(rdr, "MGoodGroupId"), GetInt(rdr, "Warehouse_Id"))] =
                    new StockQty(GetDecimal(rdr, "Stock_Qty"), GetDecimal(rdr, "Reserved_Qty"));
            if (await rdr.NextResultAsync())                  // результат 2 — по местам
                while (await rdr.ReadAsync())
                    stock.Nodes[(GetInt(rdr, "MGoodGroupId"), GetInt(rdr, "Location_Id"))] = GetDecimal(rdr, "Stock_Qty");
            return stock;
        }

        /// <summary>Склад и наименование места; у самого склада наименование места пустое.</summary>
        private static async Task<Dictionary<int, StockPlace>> ReadPlacesAsync(MySqlConnection conn, IEnumerable<int> ids)
        {
            var places = new Dictionary<int, StockPlace>();
            string list = string.Join(",", ids);
            if (list.Length == 0) return places;

            using var cmd = conn.CreateCommand();
            cmd.CommandText = $@"
                SELECT l.location_id, IF(l.location_type = 3, l.location_name, '') AS Place_Name,
                       w.location_id AS Warehouse_Id, w.location_name AS Warehouse_Name
                  FROM global_db.locations l
                  LEFT JOIN global_db.locations w ON w.location_id = global_db.Location__WarehouseId(l.location_ids)
                 WHERE l.location_id IN ({list})";
            using var rdr = await cmd.ExecuteReaderAsync();
            while (await rdr.ReadAsync())
                places[GetInt(rdr, "location_id")] =
                    new StockPlace(GetInt(rdr, "Warehouse_Id"), GetString(rdr, "Warehouse_Name"), GetString(rdr, "Place_Name"));
            return places;
        }

        /// <summary>
        /// Операции и брони одного товара за период (WhStock_Operations) — на складах, где у пользователя есть
        /// просмотр остатков. Итоги совпадают со строкой ListStockAsync с тем же отбором.
        /// </summary>
        public async Task<ListWhStockOperationsResponse> ListStockOperationsAsync(ListWhStockOperationsRequest request, UserData user)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                string warehouses = string.Join(",", await AllowedWarehouses.ReadAsync(conn, user, StockRight, 10));

                var response = new ListWhStockOperationsResponse { Result = new Result { Status = Status.Ok } };
                using var cmd = new MySqlCommand("hubtrade.WhStock_Operations", conn) { CommandType = CommandType.StoredProcedure };
                cmd.Parameters.AddWithValue("p_location_id", request.LocationId);
                cmd.Parameters.AddWithValue("p_good_id", request.ProductId);
                cmd.Parameters.AddWithValue("p_from", request.DateFrom == null ? DBNull.Value : ToLocalDateTime(request.DateFrom));
                cmd.Parameters.AddWithValue("p_to", request.DateTo == null ? DBNull.Value : ToLocalDateTime(request.DateTo));
                cmd.Parameters.AddWithValue("p_warehouse_ids", warehouses);
                using var rdr = await cmd.ExecuteReaderAsync();
                while (await rdr.ReadAsync())
                {
                    WhStockOperation operation = ReadOperation(rdr);
                    operation.Date = LocalToTimestamp(rdr["Operation_DateTime"]);
                    operation.PlaceName = GetString(rdr, "Place_Name");
                    response.Operations.Add(operation);
                }
                if (await rdr.NextResultAsync())
                    while (await rdr.ReadAsync())
                    {
                        WhStockOperation reserve = ReadOperation(rdr);
                        reserve.Date = LocalToTimestamp(rdr["Date_From"]);
                        reserve.DateEnd = LocalToTimestamp(rdr["Date_To"]);
                        reserve.AtBegin = GetInt(rdr, "Is_Begin") != 0;
                        reserve.AtEnd = GetInt(rdr, "Is_End") != 0;
                        response.Reserves.Add(reserve);
                    }
                return response;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in ListStockOperationsAsync: " + ex.Message);
                throw;
            }
        }

        /// <summary>Общие колонки обоих результатов WhStock_Operations.</summary>
        private static WhStockOperation ReadOperation(DbDataReader rdr) => new()
        {
            Qty = MyConvert.ToDecimalValue(GetDecimal(rdr, "Qty"), 2),
            WarehouseName = GetString(rdr, "Warehouse_Name"),
            ContragentName = GetString(rdr, "Contragent_Name"),
            UserBy = GetString(rdr, "User_By"),
            Document = new WhDocumentModel
            {
                Id = GetInt(rdr, "Doc_Id"),
                Number = GetString(rdr, "Doc_Number"),
                Type = new DocumentType
                {
                    Id = GetInt(rdr, "DocumentType_Id"),
                    Code = GetString(rdr, "DocumentType_Code"),
                    Name = GetString(rdr, "DocumentType_Name"),
                    Form = GetString(rdr, "DocumentType_Form")
                },
                Status = new DocumentStatus { Name = GetString(rdr, "DocumentStatus_Name") }
            }
        };

        #endregion

        /// <summary>
        /// Замечания перед переводом документа в статус toStatusId (WhDoc_CheckExecute). Проверяется
        /// исполнение, а у отгрузки на другой склад — подтверждение; для других переходов — пусто.
        /// </summary>
        public async Task<List<WhStatusCheckItem>> CheckStatusAsync(int documentId, int toStatusId, Timestamp? date)
        {
            try
            {
                var items = new List<WhStatusCheckItem>();
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();

                string toCode = string.Empty;
                string baseCode = string.Empty;
                using (var cmd = conn.CreateCommand())
                {
                    cmd.CommandText = @"
                        SELECT s.DocumentStatus_Code AS To_Code, hubtrade.WhDoc__BaseCode(r.DocumentType_Id) AS Base_Code
                          FROM hubtrade.doc_registry r
                          JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = @ToStatusId
                         WHERE r.Doc_Id = @Id";
                    cmd.Parameters.AddWithValue("@Id", documentId);
                    cmd.Parameters.AddWithValue("@ToStatusId", toStatusId);
                    using var rdr = await cmd.ExecuteReaderAsync();
                    if (await rdr.ReadAsync())
                    {
                        toCode = GetString(rdr, "To_Code");
                        baseCode = GetString(rdr, "Base_Code");
                    }
                }

                bool check = baseCode == "Order_TransferOut" ? toCode == "CONFIRMED" : toCode == "EXECUTED";
                if (!check) return items;

                using (var cmd = new MySqlCommand("hubtrade.WhDoc_CheckExecute", conn))
                {
                    cmd.CommandType = CommandType.StoredProcedure;
                    cmd.Parameters.AddWithValue("p_doc_id", documentId);
                    cmd.Parameters.AddWithValue("p_date", date == null ? DBNull.Value : ToLocalDateTime(date));
                    using var rdr = await cmd.ExecuteReaderAsync();
                    while (await rdr.ReadAsync())
                        items.Add(new WhStatusCheckItem
                        {
                            IsError = GetInt(rdr, "Is_Error") != 0,
                            Code = GetString(rdr, "Check_Code"),
                            Message = GetString(rdr, "Message")
                        });
                }
                return items;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in CheckStatusAsync: " + ex.Message);
                throw;
            }
        }

        /// <summary>
        /// «Заявка на отгрузку» (черновик) из исполненной брони (WhDoc_CreateShipment) одной транзакцией.
        /// Возвращает отгрузку, перечитанную из БД.
        /// </summary>
        public async Task<WhDocumentModel> CreateShipmentAsync(int reserveId, UserData user)
        {
            try
            {
                if (reserveId <= 0)
                    throw new ArgumentException("Не указана бронь");

                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                using var tx = await conn.BeginTransactionAsync();
                int id;
                try
                {
                    using var cmd = new MySqlCommand("hubtrade.WhDoc_CreateShipment", conn, tx);
                    cmd.CommandType = CommandType.StoredProcedure;
                    cmd.Parameters.AddWithValue("p_reserve_id", reserveId);
                    AddUser(cmd, user);
                    var pId = new MySqlParameter("p_id", MySqlDbType.Int32) { Direction = ParameterDirection.Output };
                    cmd.Parameters.Add(pId);
                    await cmd.ExecuteNonQueryAsync();
                    id = Convert.ToInt32(pId.Value);
                    await tx.CommitAsync();
                }
                catch
                {
                    await tx.RollbackAsync();
                    throw;
                }

                return await ReadDocumentAsync(conn, id, null)
                    ?? throw new InvalidOperationException("Созданная отгрузка не найдена");
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in CreateShipmentAsync: " + ex.Message);
                throw;
            }
        }

        /// <summary>
        /// Откат последнего перехода статуса документа (Doc_RevertStatus) в транзакции.
        /// Возвращает изменённые и удалённые документы (связанные документы той же операции).
        /// </summary>
        public async Task<(List<int> Updated, List<int> Deleted)> RevertStatusAsync(
            int documentId, int expectedStatusId, string expectedCode, UserData user)
        {
            try
            {
                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                return await DocStatusProcedures.RevertStatusAsync(conn, documentId, expectedStatusId, expectedCode, user);
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in RevertStatusAsync: " + ex.Message);
                throw;
            }
        }

        /// <summary>Тип документа по коду (для списка: представление или обычный тип). null — не найден.</summary>
        private static async Task<DocumentType?> ReadTypeAsync(MySqlConnection conn, string code)
        {
            using var cmd = conn.CreateCommand();
            cmd.CommandText = @"
                SELECT t.DocumentType_Id, t.DocumentType_Name, t.DocumentType_Code, t.DocumentType_Form, t.Base_Type_Id
                  FROM hubtrade.documenttypes t
                 WHERE t.DocumentType_Code = @Code
                 ORDER BY t.DocumentType_Id
                 LIMIT 1";
            cmd.Parameters.AddWithValue("@Code", code);
            using var rdr = await cmd.ExecuteReaderAsync();
            if (!await rdr.ReadAsync()) return null;
            return new DocumentType
            {
                Id = GetInt(rdr, "DocumentType_Id"),
                Name = GetString(rdr, "DocumentType_Name"),
                Code = GetString(rdr, "DocumentType_Code"),
                Form = GetString(rdr, "DocumentType_Form"),
                BaseTypeId = GetInt(rdr, "Base_Type_Id")
            };
        }

        #endregion

        #region строки сохранённого документа

        /// <summary>
        /// Добавление строк в документ (DRAFT) одной транзакцией. Документ отмечается как изменённый.
        /// Возвращает документ, перечитанный из БД.
        /// </summary>
        public async Task<WhDocumentModel> AddLinesAsync(int documentId, IEnumerable<WhDocumentLine> lines, UserData user)
        {
            try
            {
                if (documentId <= 0)
                    throw new ArgumentException("Не указан документ");

                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                using var tx = await conn.BeginTransactionAsync();
                try
                {
                    await TouchDocumentAsync(conn, tx, documentId, user);
                    await CreateLinesAsync(conn, tx, documentId, lines, user);
                    await tx.CommitAsync();
                }
                catch
                {
                    await tx.RollbackAsync();
                    throw;
                }

                return await ReadDocumentAsync(conn, documentId, null)
                    ?? throw new InvalidOperationException("Документ не найден");
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in AddLinesAsync: " + ex.Message);
                throw;
            }
        }

        /// <summary>
        /// Изменение одной строки (WhDocLine_Update): поля из маски, пустая маска — все изменяемые поля.
        /// Товар и единица измерения не меняются. Возвращает документ, перечитанный из БД.
        /// </summary>
        public async Task<WhDocumentModel> UpdateLineAsync(WhDocumentLine line, FieldMask? mask, UserData user)
        {
            try
            {
                if (line == null || line.Id <= 0)
                    throw new ArgumentException("Не указана строка документа");

                List<string> paths = LinePaths(mask);
                if (paths.Count == 0)
                    paths = LineFields.ToList();

                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();

                int documentId;
                using (var cmd = new MySqlCommand(
                    "SELECT WhDocument_Id FROM hubtrade.wh_document_lines WHERE WhDocLine_Id = @Id", conn))
                {
                    cmd.Parameters.AddWithValue("@Id", line.Id);
                    object? value = await cmd.ExecuteScalarAsync();
                    if (value == null || value == DBNull.Value)
                        throw new InvalidOperationException("Строка документа не найдена");
                    documentId = Convert.ToInt32(value);
                }

                using var tx = await conn.BeginTransactionAsync();
                try
                {
                    await TouchDocumentAsync(conn, tx, documentId, user);

                    await UpdateLineAsync(conn, tx, line, paths, user);
                    await tx.CommitAsync();
                }
                catch
                {
                    await tx.RollbackAsync();
                    throw;
                }

                return await ReadDocumentAsync(conn, documentId, null)
                    ?? throw new InvalidOperationException("Документ не найден");
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in UpdateLineAsync: " + ex.Message);
                throw;
            }
        }

        /// <summary>
        /// Массовое изменение: поля из маски (обязательна) у нескольких строк одного документа, одной
        /// транзакцией — все или ни одной. Возвращает документ, перечитанный из БД.
        /// </summary>
        public async Task<WhDocumentModel> UpdateLinesAsync(int documentId, IReadOnlyCollection<WhDocumentLine> lines, FieldMask? mask, UserData user)
        {
            try
            {
                if (documentId <= 0)
                    throw new ArgumentException("Не указан документ");
                if (lines.Count == 0)
                    throw new ArgumentException("Не указаны строки документа");
                List<string> paths = LinePaths(mask);
                if (paths.Count == 0)
                    throw new ArgumentException("Не указаны изменяемые поля строк");

                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();
                using var tx = await conn.BeginTransactionAsync();
                try
                {
                    await TouchDocumentAsync(conn, tx, documentId, user);

                    var numbers = new Dictionary<int, int>();       // Id строки — номер в документе
                    using (var cmd = new MySqlCommand(
                        "SELECT WhDocLine_Id, WhDocLine_Order FROM hubtrade.wh_document_lines WHERE WhDocument_Id = @Id", conn, tx))
                    {
                        cmd.Parameters.AddWithValue("@Id", documentId);
                        using var rdr = await cmd.ExecuteReaderAsync();
                        while (await rdr.ReadAsync())
                            numbers[rdr.GetInt32(0)] = rdr.GetInt32(1);
                    }

                    foreach (WhDocumentLine line in lines)
                    {
                        if (!numbers.TryGetValue(line.Id, out int number))
                            throw new InvalidOperationException("Строка документа не найдена: обновите документ. Ни одна строка не изменена.");
                        try
                        {
                            await UpdateLineAsync(conn, tx, line, paths, user);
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

                return await ReadDocumentAsync(conn, documentId, null)
                    ?? throw new InvalidOperationException("Документ не найден");
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in UpdateLinesAsync: " + ex.Message);
                throw;
            }
        }

        /// <summary>Изменяемые поля строки из маски; недопустимое поле — ошибка.</summary>
        private static List<string> LinePaths(FieldMask? mask)
        {
            var paths = (mask?.Paths ?? Enumerable.Empty<string>())
                .Select(p => p.Split('.')[0].Trim().ToLowerInvariant())
                .Where(p => p != "")
                .Distinct()
                .ToList();
            var wrong = paths.Where(p => !LineFields.Contains(p)).ToList();
            if (wrong.Count > 0)
                throw new ArgumentException("Эти поля строки нельзя изменить: " + string.Join(", ", wrong));
            return paths;
        }

        private static async Task UpdateLineAsync(MySqlConnection conn, MySqlTransaction tx, WhDocumentLine line,
            IEnumerable<string> paths, UserData user)
        {
            using var cmd = new MySqlCommand("hubtrade.WhDocLine_Update", conn, tx);
            cmd.CommandType = CommandType.StoredProcedure;
            var p = cmd.Parameters;
            p.AddWithValue("p_id", line.Id);
            p.AddWithValue("p_mask", string.Join(",", paths));
            p.AddWithValue("p_order", line.Order);
            p.AddWithValue("p_name", DbNullIfEmpty(line.Name));
            p.AddWithValue("p_qty", DecimalOrNull(line.Quantity));
            p.AddWithValue("p_price", DecimalOrNull(line.Price));
            p.AddWithValue("p_amount", DecimalOrNull(line.Amount));
            p.AddWithValue("p_vat_prc", DecimalOrNull(line.VatPrc));
            p.AddWithValue("p_sum_vat", DecimalOrNull(line.SumVat));
            p.AddWithValue("p_sum", DecimalOrNull(line.Sum));
            p.AddWithValue("p_comment", DbNullIfEmpty(line.Comment));
            p.AddWithValue("p_place_from_id", DbNullIfZero(line.PlaceFrom?.Id ?? 0));
            p.AddWithValue("p_place_to_id", DbNullIfZero(line.PlaceTo?.Id ?? 0));
            AddUser(cmd, user);
            await cmd.ExecuteNonQueryAsync();
        }

        /// <summary>
        /// Удаление строк документа по списку одним вызовом WhDocLine_Delete.
        /// Id строк другого документа не удаляются и возвращаются с причиной.
        /// </summary>
        public async Task<(WhDocumentModel Document, List<UndeletedItem> Undeleted)> DeleteLinesAsync(
            int documentId, IEnumerable<int> ids, UserData user)
        {
            try
            {
                if (documentId <= 0)
                    throw new ArgumentException("Не указан документ");

                var requested = ids.Where(id => id > 0).Distinct().ToList();

                using var conn = new MySqlConnection(_connectionString);
                await conn.OpenAsync();

                var own = new HashSet<int>();
                using (var cmd = new MySqlCommand(
                    "SELECT WhDocLine_Id FROM hubtrade.wh_document_lines WHERE WhDocument_Id = @Id", conn))
                {
                    cmd.Parameters.AddWithValue("@Id", documentId);
                    using var rdr = await cmd.ExecuteReaderAsync();
                    while (await rdr.ReadAsync())
                        own.Add(rdr.GetInt32(0));
                }

                var undeleted = requested.Where(id => !own.Contains(id))
                    .Select(id => new UndeletedItem { Id = id, Reason = "Строка не относится к документу" })
                    .ToList();
                var toDelete = requested.Where(own.Contains).ToList();

                using var tx = await conn.BeginTransactionAsync();
                try
                {
                    await TouchDocumentAsync(conn, tx, documentId, user);
                    var notDeleted = await DeleteIdsProcedure.ExecuteAsync(conn, "hubtrade.WhDocLine_Delete", toDelete, tx);
                    foreach (var item in notDeleted)
                        item.Reason = "Строку изменять нельзя: документ не в статусе «Черновик»";
                    undeleted.AddRange(notDeleted);
                    await tx.CommitAsync();
                }
                catch
                {
                    await tx.RollbackAsync();
                    throw;
                }

                var document = await ReadDocumentAsync(conn, documentId, null)
                    ?? throw new InvalidOperationException("Документ не найден");
                return (document, undeleted);
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error in DeleteLinesAsync: " + ex.Message);
                throw;
            }
        }

        /// <summary>
        /// Проверка статуса (категория DRAFT) и отметка об изменении документа: WhDoc_Update с пустой маской.
        /// </summary>
        private static Task TouchDocumentAsync(MySqlConnection conn, MySqlTransaction tx, int documentId, UserData user) =>
            UpdateHeaderAsync(conn, tx, new WhDocumentModel { Id = documentId }, Array.Empty<string>(), user);

        #endregion

        #region внутренние методы: запись

        private static async Task<int> CreateHeaderAsync(MySqlConnection conn, MySqlTransaction tx, WhDocumentModel d, UserData user)
        {
            using var cmd = new MySqlCommand("hubtrade.WhDoc_Create", conn, tx);
            cmd.CommandType = CommandType.StoredProcedure;
            cmd.Parameters.AddWithValue("p_type_id", d.Type?.Id ?? 0);
            AddHeaderFields(cmd, d);
            AddUser(cmd, user);
            var pId = new MySqlParameter("p_id", MySqlDbType.Int32) { Direction = ParameterDirection.Output };
            cmd.Parameters.Add(pId);
            await cmd.ExecuteNonQueryAsync();
            return Convert.ToInt32(pId.Value);
        }

        private static async Task UpdateHeaderAsync(MySqlConnection conn, MySqlTransaction tx, WhDocumentModel d,
            IEnumerable<string> headerMask, UserData user)
        {
            using var cmd = new MySqlCommand("hubtrade.WhDoc_Update", conn, tx);
            cmd.CommandType = CommandType.StoredProcedure;
            cmd.Parameters.AddWithValue("p_id", d.Id);
            cmd.Parameters.AddWithValue("p_mask", string.Join(",", headerMask));
            AddHeaderFields(cmd, d);
            AddUser(cmd, user);
            await cmd.ExecuteNonQueryAsync();
        }

        private static async Task SetDateFactAsync(MySqlConnection conn, MySqlTransaction tx, WhDocumentModel d, UserData user)
        {
            using var cmd = new MySqlCommand("hubtrade.WhDoc_SetDateFact", conn, tx);
            cmd.CommandType = CommandType.StoredProcedure;
            cmd.Parameters.AddWithValue("p_id", d.Id);
            cmd.Parameters.AddWithValue("p_date_fact", d.DateFact == null ? DBNull.Value : ToLocalDateTime(d.DateFact));
            AddUser(cmd, user);
            await cmd.ExecuteNonQueryAsync();
        }

        // Поля заголовка в порядке параметров WhDoc_Create / WhDoc_Update (после p_type_id / p_mask)
        private static void AddHeaderFields(MySqlCommand cmd, WhDocumentModel d)
        {
            var p = cmd.Parameters;
            p.AddWithValue("p_number", DbNullIfEmpty(d.Number));
            p.AddWithValue("p_date", d.Date == null ? DBNull.Value : ToLocalDate(d.Date));
            p.AddWithValue("p_date_plan", d.DatePlan == null ? DBNull.Value : ToLocalDateTime(d.DatePlan));
            p.AddWithValue("p_reserve_days", DbNullIfZero(d.ReserveDays));
            p.AddWithValue("p_contragent_from_id", DbNullIfZero(d.ContragentFrom?.Id ?? 0));
            p.AddWithValue("p_contragent_to_id", DbNullIfZero(d.ContragentTo?.Id ?? 0));
            p.AddWithValue("p_via_contragent_id", DbNullIfZero(d.ViaContragent?.Id ?? 0));
            p.AddWithValue("p_location_from_id", DbNullIfZero(d.LocationFrom?.Id ?? 0));
            p.AddWithValue("p_location_to_id", DbNullIfZero(d.LocationTo?.Id ?? 0));
            p.AddWithValue("p_is_own_transfer", d.IsOwnTransfer ? 1 : 0);
            p.AddWithValue("p_contract_id", DbNullIfZero(d.Contract?.Id ?? 0));
            p.AddWithValue("p_request_id", DbNullIfZero(d.Request?.Id ?? 0));
            p.AddWithValue("p_basis_id", DbNullIfZero(d.Basis?.Id ?? 0));
            p.AddWithValue("p_currency_id", DbNullIfZero(d.Currency?.Id ?? 0));
            p.AddWithValue("p_comment", DbNullIfEmpty(d.Comment));
        }

        private static async Task CreateLinesAsync(MySqlConnection conn, MySqlTransaction tx, int documentId,
            IEnumerable<WhDocumentLine> lines, UserData user)
        {
            foreach (var line in lines)
            {
                using var cmd = new MySqlCommand("hubtrade.WhDocLine_Create", conn, tx);
                cmd.CommandType = CommandType.StoredProcedure;
                var p = cmd.Parameters;
                p.AddWithValue("p_document_id", documentId);
                p.AddWithValue("p_order", line.Order);                  // 0 — следующий номер
                p.AddWithValue("p_good_id", line.Product?.Id ?? 0);
                p.AddWithValue("p_name", DbNullIfEmpty(line.Name));
                p.AddWithValue("p_unit_id", DbNullIfZero(line.Unit?.Id ?? 0));
                p.AddWithValue("p_qty", DecimalOrNull(line.Quantity));
                p.AddWithValue("p_price", DecimalOrNull(line.Price));
                p.AddWithValue("p_amount", DecimalOrNull(line.Amount));
                p.AddWithValue("p_vat_prc", DecimalOrNull(line.VatPrc));
                p.AddWithValue("p_sum_vat", DecimalOrNull(line.SumVat));
                p.AddWithValue("p_sum", DecimalOrNull(line.Sum));
                p.AddWithValue("p_comment", DbNullIfEmpty(line.Comment));
                p.AddWithValue("p_place_from_id", DbNullIfZero(line.PlaceFrom?.Id ?? 0));
                p.AddWithValue("p_place_to_id", DbNullIfZero(line.PlaceTo?.Id ?? 0));
                AddUser(cmd, user);
                p.Add(new MySqlParameter("p_id", MySqlDbType.Int32) { Direction = ParameterDirection.Output });
                await cmd.ExecuteNonQueryAsync();
            }
        }

        // Все строки документа удаляются через WhDocLine_Delete: процедура проверяет статус DRAFT
        private static async Task DeleteLinesAsync(MySqlConnection conn, MySqlTransaction tx, int documentId)
        {
            var ids = new List<int>();
            using (var cmd = new MySqlCommand(
                "SELECT WhDocLine_Id FROM hubtrade.wh_document_lines WHERE WhDocument_Id = @Id", conn, tx))
            {
                cmd.Parameters.AddWithValue("@Id", documentId);
                using var rdr = await cmd.ExecuteReaderAsync();
                while (await rdr.ReadAsync())
                    ids.Add(rdr.GetInt32(0));
            }

            var undeleted = await DeleteIdsProcedure.ExecuteAsync(conn, "hubtrade.WhDocLine_Delete", ids, tx);
            if (undeleted.Count > 0)
                throw new InvalidOperationException("Строки документа не удалены: документ не в статусе «Черновик»");
        }

        private static void AddUser(MySqlCommand cmd, UserData user) => DocStatusProcedures.AddUser(cmd, user);

        #endregion

        #region внутренние методы: чтение

        private const string HeaderSelect = @"
            SELECT d.WhDocument_Id, d.DocumentType_Id, d.DocumentStatus_Id, d.Status_Code, d.Status_Date, d.WhDocument_Number,
                   d.WhDocument_Date, d.WhDocument_DatePlan, d.WhDocument_DateFact, d.Reserve_Days, d.Reserve_Date_From, d.Reserve_Date_To, d.IsOwnTransfer, d.WhDocument_Comment,
                   d.create_at, d.create_by, d.create_userid, d.update_at, d.update_by, d.update_userid,
                   t.DocumentType_Name, t.DocumentType_Code, t.DocumentType_Form,
                   hubtrade.Doc__StatusName(CASE WHEN @ViewId > 0 THEN @ViewId ELSE d.DocumentType_Id END, d.DocumentStatus_Id) AS Status_Name,
                   hubtrade.Doc__StatusShort(CASE WHEN @ViewId > 0 THEN @ViewId ELSE d.DocumentType_Id END, d.DocumentStatus_Id) AS Status_Short,
                   ss.DocumentStatus_Order AS Status_Order, ss.Is_Base AS Status_IsBase,
                   d.LocationFrom_Id, lf.location_name AS LocFrom_Name, lf.location_names AS LocFrom_Names,
                   lf.location_type AS LocFrom_Type, lf.location_ParentId AS LocFrom_ParentId,
                   d.LocationTo_Id, lt.location_name AS LocTo_Name, lt.location_names AS LocTo_Names,
                   lt.location_type AS LocTo_Type, lt.location_ParentId AS LocTo_ParentId,
                   d.ContragentFrom_Id, cf.MCODE_SUBJ AS CgFrom_Name, cf.TYPE_SUBJ AS CgFrom_Type,
                   cf.TIN_SUBJ AS CgFrom_Tin, cf.PIN_SUBJ AS CgFrom_Pin, cf.Prefix AS CgFrom_Prefix,
                   d.ContragentTo_Id, ct.MCODE_SUBJ AS CgTo_Name, ct.TYPE_SUBJ AS CgTo_Type,
                   ct.TIN_SUBJ AS CgTo_Tin, ct.PIN_SUBJ AS CgTo_Pin, ct.Prefix AS CgTo_Prefix,
                   d.ViaContragent_Id, cv.MCODE_SUBJ AS CgVia_Name, cv.TYPE_SUBJ AS CgVia_Type,
                   cv.TIN_SUBJ AS CgVia_Tin, cv.PIN_SUBJ AS CgVia_Pin, cv.Prefix AS CgVia_Prefix,
                   d.Contract_Id, c.contract_Number, c.contract_Date, c.contract_Name,
                   d.Request_Id, r.Doc_Number AS Req_Number, r.Doc_Date AS Req_Date,
                   r.DocumentType_Id AS Req_TypeId, rt.DocumentType_Code AS Req_TypeCode, rt.DocumentType_Name AS Req_TypeName,
                   d.Basis_Id, b.Doc_Number AS Bas_Number, b.Doc_Date AS Bas_Date,
                   b.DocumentType_Id AS Bas_TypeId, bt.DocumentType_Code AS Bas_TypeCode, bt.DocumentType_Name AS Bas_TypeName,
                   d.CurrencyId, cur.Abbrev AS Cur_Abbrev, cur.Code AS Cur_Code, cur.Name AS Cur_Name,
                   d.Sum_NoVat AS Tot_Amount, d.Sum_Vat AS Tot_SumVat, d.Sum_Total AS Tot_Sum
              FROM hubtrade.v_wh_documents d
              JOIN hubtrade.documenttypes t ON t.DocumentType_Id = d.DocumentType_Id
              JOIN hubtrade.documentstatuses ss ON ss.DocumentStatus_Id = d.DocumentStatus_Id
              LEFT JOIN global_db.locations lf ON lf.location_id = d.LocationFrom_Id
              LEFT JOIN global_db.locations lt ON lt.location_id = d.LocationTo_Id
              LEFT JOIN global_db.m_subject cf ON cf.ID_M_SUBJ = d.ContragentFrom_Id
              LEFT JOIN global_db.m_subject ct ON ct.ID_M_SUBJ = d.ContragentTo_Id
              LEFT JOIN global_db.m_subject cv ON cv.ID_M_SUBJ = d.ViaContragent_Id
              LEFT JOIN hubtrade.v_contracts c ON c.contract_id = d.Contract_Id
              LEFT JOIN hubtrade.doc_registry r ON r.Doc_Id = d.Request_Id
              LEFT JOIN hubtrade.documenttypes rt ON rt.DocumentType_Id = r.DocumentType_Id
              LEFT JOIN hubtrade.doc_registry b ON b.Doc_Id = d.Basis_Id
              LEFT JOIN hubtrade.documenttypes bt ON bt.DocumentType_Id = b.DocumentType_Id
              LEFT JOIN global_db.rfr_currency cur ON cur.CurrencyId = d.CurrencyId
            ";

        /// <summary>
        /// Заголовок для списка: строки list_rows (документ или его ордер-представление).
        /// Наименования статусов — представления строки, у строки документа — его типа.
        /// </summary>
        private static readonly string ListSelect = MakeListSelect();

        private static string MakeListSelect()
        {
            string s = HeaderSelect;
            string Replace(string text, string from, string to)
            {
                if (!text.Contains(from))
                    throw new InvalidOperationException("ListSelect: не найден фрагмент HeaderSelect: " + from);
                return text.Replace(from, to);
            }
            s = Replace(s, "SELECT d.WhDocument_Id,", "SELECT lr.Row_View_Id, lr.Row_Date, lr.Row_Num, d.WhDocument_Id,");
            s = Replace(s, "CASE WHEN @ViewId > 0 THEN @ViewId ELSE d.DocumentType_Id END",
                           "IF(lr.Row_View_Id > 0, lr.Row_View_Id, d.DocumentType_Id)");
            s = System.Text.RegularExpressions.Regex.Replace(s, @"FROM hubtrade\.v_wh_documents d(?=\s)",
                "FROM list_rows lr JOIN hubtrade.v_wh_documents d ON d.WhDocument_Id = lr.Row_Doc_Id");
            return s;
        }

        private const string LinesSelect = @"
            SELECT l.WhDocLine_Id, l.WhDocument_Id, l.WhDocLine_Order, l.MGoodGroupId, l.WhDocLine_Name, l.UnitId,
                   l.WhDocLine_Qty, l.WhDocLine_Price, l.WhDocLine_Amount, l.WhDocLine_VatPrc,
                   l.WhDocLine_SumVat, l.WhDocLine_Sum, l.WhDocLine_Comment,
                   l.PlaceFrom_Id, pf.location_name AS PlaceFrom_Name, pf.location_codes AS PlaceFrom_Codes, pf.location_ParentId AS PlaceFrom_ParentId,
                   l.PlaceTo_Id, pt.location_name AS PlaceTo_Name, pt.location_codes AS PlaceTo_Codes, pt.location_ParentId AS PlaceTo_ParentId,
                   l.create_at, l.create_by, l.create_userid, l.update_at, l.update_by, l.update_userid,
                   g.MCode AS Good_MCode, g.Name AS Good_Name, g.OurGoodCode AS Good_OurCode,
                   g.ProducerGoodCode AS Good_ProducerCode, g.UnitId AS Good_UnitId, g.IKPU AS Good_Ikpu,
                   u.Short AS Unit_Short, u.Rem AS Unit_Rem, u.Code AS Unit_Code
              FROM hubtrade.wh_document_lines l
              LEFT JOIN global_db.rfr_goods_tree g ON g.MGoodGroupId = l.MGoodGroupId
              LEFT JOIN global_db.rfr_units u ON u.UnitId = l.UnitId
              LEFT JOIN global_db.locations pf ON pf.location_id = l.PlaceFrom_Id
              LEFT JOIN global_db.locations pt ON pt.location_id = l.PlaceTo_Id
             WHERE l.WhDocument_Id = @Id
             ORDER BY l.WhDocLine_Order";

        private static string LocationBranchCte(string name, string param) => $@"{name} AS (
                        SELECT l.location_id AS id FROM global_db.locations l WHERE l.location_id = {param}
                        UNION
                        SELECT l.location_id FROM global_db.locations l JOIN {name} b ON l.location_ParentId = b.id)";

        private async Task<WhDocumentModel?> ReadDocumentAsync(MySqlConnection conn, int id, FieldMask? mask)
        {
            WhDocumentModel? doc = null;
            using (var cmd = conn.CreateCommand())
            {
                cmd.CommandText = HeaderSelect + " WHERE d.WhDocument_Id = @Id";
                cmd.Parameters.AddWithValue("@Id", id);
                cmd.Parameters.AddWithValue("@ViewId", 0);        // наименования статусов — по типу документа
                using var rdr = await cmd.ExecuteReaderAsync();
                if (await rdr.ReadAsync())
                    doc = FillDocument(rdr);
            }
            if (doc == null)
                return null;

            var paths = mask?.Paths.Select(p => p.Split('.')[0].ToLowerInvariant()).ToHashSet() ?? new HashSet<string>();
            bool all = paths.Count == 0;

            if (all || paths.Contains(LinesField))
            {
                using var cmd = conn.CreateCommand();
                cmd.CommandText = LinesSelect;
                cmd.Parameters.AddWithValue("@Id", id);
                using var rdr = await cmd.ExecuteReaderAsync();
                while (await rdr.ReadAsync())
                    doc.Lines.Add(FillLine(rdr));
            }

            return doc;
        }

        private static WhDocumentModel FillDocument(DbDataReader rdr)
        {
            var d = new WhDocumentModel
            {
                Id = GetInt(rdr, "WhDocument_Id"),
                Number = GetString(rdr, "WhDocument_Number"),
                Date = GetTimestamp(rdr, "WhDocument_Date"),
                DatePlan = GetTimestamp(rdr, "WhDocument_DatePlan"),
                DateFact = GetTimestamp(rdr, "WhDocument_DateFact"),
                ReserveDays = GetInt(rdr, "Reserve_Days"),
                ReserveDateFrom = GetTimestamp(rdr, "Reserve_Date_From"),
                ReserveDateTo = GetTimestamp(rdr, "Reserve_Date_To"),
                IsOwnTransfer = GetInt(rdr, "IsOwnTransfer") != 0,
                Comment = GetString(rdr, "WhDocument_Comment"),
                Type = new DocumentType
                {
                    Id = GetInt(rdr, "DocumentType_Id"),
                    Name = GetString(rdr, "DocumentType_Name"),
                    Code = GetString(rdr, "DocumentType_Code"),
                    Form = GetString(rdr, "DocumentType_Form")
                },
                Audit = GetAudit(rdr, withUpdate: true),
                Amount = GetDecimalValue(rdr, "Tot_Amount"),
                SumVat = GetDecimalValue(rdr, "Tot_SumVat"),
                Sum = GetDecimalValue(rdr, "Tot_Sum")
            };

            d.Status = new DocumentStatus
            {
                Id = GetInt(rdr, "DocumentStatus_Id"),
                DocumentTypeId = d.Type.Id,
                Code = GetString(rdr, "Status_Code"),
                IsBase = GetInt(rdr, "Status_IsBase") != 0,
                Name = GetString(rdr, "Status_Name"),
                Short = GetString(rdr, "Status_Short"),
                Order = GetInt(rdr, "Status_Order")
            };
            d.StatusDate = GetTimestamp(rdr, "Status_Date");

            d.LocationFrom = GetLocation(rdr, "LocationFrom_Id", "LocFrom_");
            d.LocationTo = GetLocation(rdr, "LocationTo_Id", "LocTo_");
            d.ContragentFrom = GetContragent(rdr, "ContragentFrom_Id", "CgFrom_");
            d.ContragentTo = GetContragent(rdr, "ContragentTo_Id", "CgTo_");
            d.ViaContragent = GetContragent(rdr, "ViaContragent_Id", "CgVia_");

            if (!IsNull(rdr, "Contract_Id"))
                d.Contract = new ContractModel
                {
                    Id = GetInt(rdr, "Contract_Id"),
                    Number = GetString(rdr, "contract_Number"),
                    Name = GetString(rdr, "contract_Name"),
                    Date = GetTimestamp(rdr, "contract_Date")
                };

            d.Request = GetLinkedDocument(rdr, "Request_Id", "Req_");
            d.Basis = GetLinkedDocument(rdr, "Basis_Id", "Bas_");

            if (!IsNull(rdr, "CurrencyId"))
            {
                d.Currency = new Currency { Id = GetInt(rdr, "CurrencyId"), Abbrev = GetString(rdr, "Cur_Abbrev") };
                if (!IsNull(rdr, "Cur_Code")) d.Currency.Code = GetString(rdr, "Cur_Code");
                if (!IsNull(rdr, "Cur_Name")) d.Currency.Name = GetString(rdr, "Cur_Name");
            }

            return d;
        }

        private static WhDocumentLine FillLine(DbDataReader rdr)
        {
            var line = new WhDocumentLine
            {
                Id = GetInt(rdr, "WhDocLine_Id"),
                WhDocumentId = GetInt(rdr, "WhDocument_Id"),
                Order = GetInt(rdr, "WhDocLine_Order"),
                Name = GetString(rdr, "WhDocLine_Name"),
                Comment = GetString(rdr, "WhDocLine_Comment"),
                Quantity = GetDecimalValue(rdr, "WhDocLine_Qty"),
                Price = GetDecimalValue(rdr, "WhDocLine_Price"),
                Amount = GetDecimalValue(rdr, "WhDocLine_Amount"),
                VatPrc = GetDecimalValue(rdr, "WhDocLine_VatPrc"),
                SumVat = GetDecimalValue(rdr, "WhDocLine_SumVat"),
                Sum = GetDecimalValue(rdr, "WhDocLine_Sum"),
                Product = new Product
                {
                    Id = GetInt(rdr, "MGoodGroupId"),
                    Name = GetString(rdr, "Good_MCode"),
                    NameOur = GetString(rdr, "Good_Name"),
                    OurCode = GetString(rdr, "Good_OurCode"),
                    ProducerCode = GetString(rdr, "Good_ProducerCode"),
                    Ikpu = GetString(rdr, "Good_Ikpu"),
                    UnitId = GetInt(rdr, "Good_UnitId")
                },
                Audit = GetAudit(rdr, withUpdate: true)
            };

            if (!IsNull(rdr, "UnitId"))
            {
                line.Unit = new Unit { Id = GetInt(rdr, "UnitId"), Short = GetString(rdr, "Unit_Short"), Rem = GetString(rdr, "Unit_Rem") };
                if (!IsNull(rdr, "Unit_Code")) line.Unit.Code = GetString(rdr, "Unit_Code");
            }
            line.PlaceFrom = GetPlace(rdr, "PlaceFrom_");
            line.PlaceTo = GetPlace(rdr, "PlaceTo_");
            return line;
        }

        /// <summary>Место хранения строки (Id, наименование, полное краткое обозначение); null — без места.</summary>
        private static Location? GetPlace(DbDataReader rdr, string prefix)
        {
            if (IsNull(rdr, prefix + "Id")) return null;
            return new Location
            {
                Id = GetInt(rdr, prefix + "Id"),
                ParentId = GetInt(rdr, prefix + "ParentId"),
                Name = GetString(rdr, prefix + "Name"),
                Codes = GetString(rdr, prefix + "Codes"),
                Type = LocationType.LocationStorage
            };
        }

        private static Location? GetLocation(DbDataReader rdr, string idField, string prefix)
        {
            if (IsNull(rdr, idField)) return null;
            return new Location
            {
                Id = GetInt(rdr, idField),
                ParentId = GetInt(rdr, prefix + "ParentId"),
                Name = GetString(rdr, prefix + "Name"),
                Names = GetString(rdr, prefix + "Names"),
                Type = GetInt(rdr, prefix + "Type") switch
                {
                    0 => LocationType.LocationCountry,
                    1 => LocationType.LocationCity,
                    3 => LocationType.LocationStorage,
                    _ => LocationType.LocationWarehouse
                }
            };
        }

        private static Contragent? GetContragent(DbDataReader rdr, string idField, string prefix)
        {
            if (IsNull(rdr, idField)) return null;
            var c = new Contragent
            {
                Id = GetInt(rdr, idField),
                Name = GetString(rdr, prefix + "Name"),
                Prefix = GetString(rdr, prefix + "Prefix")
            };
            switch (IsNull(rdr, prefix + "Type") ? 2 : GetInt(rdr, prefix + "Type"))
            {
                case 0: c.Type = ContragentType.Entity; c.Taxno = GetString(rdr, prefix + "Tin"); break;
                case 1: c.Type = ContragentType.Person; c.Taxno = GetString(rdr, prefix + "Pin"); break;
                default: c.Type = ContragentType.Unknown; break;
            }
            return c;
        }

        // Заявка или основание: id, тип, номер, дата
        private static WhDocumentModel? GetLinkedDocument(DbDataReader rdr, string idField, string prefix)
        {
            if (IsNull(rdr, idField)) return null;
            return new WhDocumentModel
            {
                Id = GetInt(rdr, idField),
                Number = GetString(rdr, prefix + "Number"),
                Date = GetTimestamp(rdr, prefix + "Date"),
                Type = new DocumentType
                {
                    Id = GetInt(rdr, prefix + "TypeId"),
                    Code = GetString(rdr, prefix + "TypeCode"),
                    Name = GetString(rdr, prefix + "TypeName")
                }
            };
        }

        /// <summary>
        /// Аудит записи из колонок create_at/by/userid и (withUpdate) update_at/by/userid.
        /// Все колонки пустые — null.
        /// </summary>
        private static AuditInfo? GetAudit(DbDataReader rdr, bool withUpdate)
        {
            bool noCreate = IsNull(rdr, "create_at") && IsNull(rdr, "create_by") && IsNull(rdr, "create_userid");
            bool noUpdate = !withUpdate
                || (IsNull(rdr, "update_at") && IsNull(rdr, "update_by") && IsNull(rdr, "update_userid"));
            if (noCreate && noUpdate) return null;

            var audit = new AuditInfo
            {
                CreateAt = GetTimestamp(rdr, "create_at"),
                CreateBy = GetString(rdr, "create_by"),
                CreateUserid = GetInt(rdr, "create_userid")
            };
            if (withUpdate)
            {
                audit.UpdateAt = GetTimestamp(rdr, "update_at");
                audit.UpdateBy = GetString(rdr, "update_by");
                audit.UpdateUserid = GetInt(rdr, "update_userid");
            }
            return audit;
        }

        #endregion

        #region преобразования

        private static bool IsNull(DbDataReader rdr, string field) => rdr[field] == DBNull.Value;

        private static int GetInt(DbDataReader rdr, string field) =>
            IsNull(rdr, field) ? 0 : Convert.ToInt32(rdr[field]);

        private static string GetString(DbDataReader rdr, string field) =>
            IsNull(rdr, field) ? "" : rdr[field].ToString() ?? "";

        // Даты в БД — местное время сервера
        private static Timestamp? GetTimestamp(DbDataReader rdr, string field) =>
            IsNull(rdr, field)
                ? null
                : Timestamp.FromDateTime(DateTime.SpecifyKind(Convert.ToDateTime(rdr[field]), DateTimeKind.Local).ToUniversalTime());

        private static decimal GetDecimal(DbDataReader rdr, string field) =>
            IsNull(rdr, field) ? 0m : Convert.ToDecimal(rdr[field]);

        private static DecimalValue GetDecimalValue(DbDataReader rdr, string field) =>
            MyConvert.ToDecimalValue(IsNull(rdr, field) ? 0m : Convert.ToDecimal(rdr[field]), 2);

        private static DateTime ToLocalDate(Timestamp ts) => ts.ToDateTime().ToLocalTime().Date;

        private static DateTime ToLocalDateTime(Timestamp ts) => ts.ToDateTime().ToLocalTime();

        private static object DecimalOrNull(DecimalValue? value) =>
            value == null ? DBNull.Value : MyConvert.ToDecimal(value);

        // 0 — нет ссылки: в БД пишется NULL
        private static object DbNullIfZero(int value) => value == 0 ? DBNull.Value : value;

        // Пустая строка — NULL
        private static object DbNullIfEmpty(string? value) => string.IsNullOrWhiteSpace(value) ? DBNull.Value : value;

        #endregion
    }
}
