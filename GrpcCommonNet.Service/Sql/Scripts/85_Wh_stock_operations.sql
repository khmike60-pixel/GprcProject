-- 85. Остатки: операции и брони товара, остатки по местам, склады по правам.
--     * GetAllowedWarehouses (новая) — склады, на которых у пользователя есть право
--       на объект (остатки, вид документа).
--     * WhStock_Operations (новая) — операции и брони одного товара за период.
--     * WhStock_Get, WhStock_Turnover — новые параметры: склады, доступные
--       пользователю, и обороты по каждому месту.
--     * WhDoc__ReservePeriod (новая) — период брони документа; WhDoc__IsReserved
--       считается по нему, правила брони прежние.
--     Выполнять после 84 и сразу обновить сервер: прежний сервер не передаёт новые
--     параметры, и форма «Остатки» в нём не откроется.
--     Таблицы, данные и триггеры не меняются. Можно повторять.

DROP PROCEDURE IF EXISTS hubtrade.GetAllowedWarehouses;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`GetAllowedWarehouses`(
  IN _UserId INT,
  IN _Code   VARCHAR(100),       -- объект прав: WhStock, Doc.Request_Input
  IN _Value  INT)                -- наименьшее право: 10 — просмотр, 30 — редактирование
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Склады (Location_Id), на которых у пользователя есть право _Value на объект
-- _Code: по субъектам с подходящей ролью. Субъект без склада — все склады,
-- субъект города или региона — склады внутри него. Организация субъекта не
-- учитывается: она проверяется при записи документа (GetDocumentRights).
-- Тип документа без своего объекта прав берёт права ближайшего родителя.
-- Объект не описан в локальных правах — все склады.
-- Использует: v_doc_type_objects
-- Используется: AllowedWarehouses.ReadAsync (выбор склада в документах, остатки)
-- ---------------------------------------------------------------------
  DECLARE v_object_id INT;

  SET v_object_id = COALESCE(
    (SELECT o.Right_Object_Id FROM hubtrade.right_objects o WHERE o.Right_Object_Code = _Code LIMIT 1),
    (SELECT t.Right_Object_Id FROM hubtrade.v_doc_type_objects t WHERE CONCAT('Doc.', t.DocumentType_Code) = _Code LIMIT 1));

  SELECT l.location_id AS Location_Id
    FROM global_db.locations l
   WHERE l.location_type = 2
     AND (v_object_id IS NULL
       OR EXISTS (SELECT 1
                    FROM hubtrade.right_subjects s
                   WHERE s.Subject_UserId = _UserId
                     AND (s.Location_Id IS NULL OR FIND_IN_SET(s.Location_Id, l.location_ids) > 0)
                     AND (s.Subject_IsAdmin = 1
                       OR EXISTS (SELECT 1
                                    FROM hubtrade.subject_roles sr
                                    JOIN hubtrade.role_rights rr ON rr.Role_Id = sr.Role_Id
                                   WHERE sr.Right_Subject_Id = s.Subject_Id
                                     AND rr.Right_Object_Id = v_object_id
                                     AND rr.Right_Values_Value >= _Value))));
end$$
DELIMITER ;

DROP FUNCTION IF EXISTS hubtrade.WhDoc__ReservePeriod;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`WhDoc__ReservePeriod`(
  p_doc_id INT) RETURNS varchar(40) CHARSET utf8mb4
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: период, в котором документ держит товар занятым на складе-
-- отправителе: 'начало,окончание' (ГГГГ-ММ-ДД чч:мм:сс, окончание не входит);
-- окончания ещё нет — 'начало,'. NULL — товар не занимался.
-- Определяется по статусам документа и их истории:
--   * Заявка на бронь — пока она в EXECUTED и идёт срок: начало — дата статуса,
--     но не раньше начала срока; окончание — день после срока, а если бронь
--     снята раньше — дата нового статуса. Снята отгрузкой, у которой фактическая
--     дата раньше, — эта дата.
--   * Отгрузка на другой склад — с подтверждения до приёма, отказа или отмены.
--   * Документ в DRAFT ничего не занимает, прочие документы — тоже.
-- Используется: WhDoc__IsReserved, WhStock_Operations
-- ---------------------------------------------------------------------
  DECLARE v_base     VARCHAR(100);
  DECLARE v_code     VARCHAR(30);
  DECLARE v_from     DATE;
  DECLARE v_to       DATE;
  DECLARE v_active   VARCHAR(30);        -- категории статусов, в которых товар занят
  DECLARE v_start_id INT;
  DECLARE v_start    DATETIME;
  DECLARE v_end      DATETIME;
  DECLARE v_ship     DATETIME;

  SET v_code = (SELECT s.DocumentStatus_Code
                  FROM hubtrade.doc_registry r
                  JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
                 WHERE r.Doc_Id = p_doc_id);
  SET v_base = (SELECT hubtrade.WhDoc__BaseCode(r.DocumentType_Id) FROM hubtrade.doc_registry r WHERE r.Doc_Id = p_doc_id);
  SET v_active = CASE v_base WHEN 'Request_Reserve' THEN 'EXECUTED'
                             WHEN 'Order_TransferOut' THEN 'CONFIRMED,INPROCESS' END;
  IF v_active IS NULL OR v_code IS NULL OR v_code = 'DRAFT' THEN
    RETURN NULL;
  END IF;

  -- последний вход в занятое состояние и выход из него
  SET v_start_id = (SELECT MAX(h.History_Id)
                      FROM hubtrade.document_status_history h
                      JOIN hubtrade.documentstatuses t ON t.DocumentStatus_Id = h.To_Status_Id
                      LEFT JOIN hubtrade.documentstatuses f ON f.DocumentStatus_Id = h.From_Status_Id
                     WHERE h.Doc_Id = p_doc_id
                       AND FIND_IN_SET(t.DocumentStatus_Code, v_active) > 0
                       AND FIND_IN_SET(IFNULL(f.DocumentStatus_Code, ''), v_active) = 0);
  SET v_start = (SELECT h.Status_Date FROM hubtrade.document_status_history h WHERE h.History_Id = v_start_id);
  IF v_start IS NULL THEN
    RETURN NULL;
  END IF;
  SET v_end = (SELECT h.Status_Date
                 FROM hubtrade.document_status_history h
                 JOIN hubtrade.documentstatuses t ON t.DocumentStatus_Id = h.To_Status_Id
                WHERE h.Doc_Id = p_doc_id AND h.History_Id > v_start_id
                  AND FIND_IN_SET(t.DocumentStatus_Code, v_active) = 0
                ORDER BY h.History_Id
                LIMIT 1);
  IF v_base = 'Request_Reserve' THEN
    IF v_end IS NOT NULL THEN
      SET v_ship = (SELECT MIN(d.WhDocument_DateFact)
                      FROM hubtrade.doc_registry r
                      JOIN hubtrade.wh_documents d ON d.WhDocument_Id = r.Doc_Id
                      JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
                     WHERE r.Basis_Id = p_doc_id
                       AND s.DocumentStatus_Code = 'EXECUTED'
                       AND hubtrade.WhDoc__BaseCode(r.DocumentType_Id) = 'Request_Shipment');
      SET v_end = LEAST(v_end, IFNULL(v_ship, v_end));
    END IF;
    -- срок брони
    SET v_from = (SELECT d.Reserve_Date_From FROM hubtrade.wh_documents d WHERE d.WhDocument_Id = p_doc_id);
    SET v_to   = (SELECT d.Reserve_Date_To   FROM hubtrade.wh_documents d WHERE d.WhDocument_Id = p_doc_id);
    SET v_start = GREATEST(v_start, IFNULL(CAST(v_from AS DATETIME), v_start));
    IF v_to IS NOT NULL THEN
      SET v_end = LEAST(IFNULL(v_end, CAST(v_to + INTERVAL 1 DAY AS DATETIME)), CAST(v_to + INTERVAL 1 DAY AS DATETIME));
    END IF;
  END IF;
  IF v_end <= v_start THEN
    RETURN NULL;
  END IF;
  RETURN CONCAT(DATE_FORMAT(v_start, '%Y-%m-%d %H:%i:%s'), ',', IFNULL(DATE_FORMAT(v_end, '%Y-%m-%d %H:%i:%s'), ''));
END$$
DELIMITER ;

DROP FUNCTION IF EXISTS hubtrade.WhDoc__IsReserved;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`WhDoc__IsReserved`(
  p_doc_id   INT,
  p_datetime DATETIME) RETURNS tinyint(1)
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: 1, если документ держит товар занятым на складе-отправителе на
-- момент p_datetime. Правила — в WhDoc__ReservePeriod.
-- Используется: WhStock__Reserved, WhStock_Get, WhStock_Operations
-- ---------------------------------------------------------------------
  DECLARE v_period VARCHAR(40) DEFAULT hubtrade.WhDoc__ReservePeriod(p_doc_id);
  DECLARE v_moment VARCHAR(19) DEFAULT DATE_FORMAT(p_datetime, '%Y-%m-%d %H:%i:%s');

  RETURN v_period IS NOT NULL
     AND SUBSTRING_INDEX(v_period, ',', 1) <= v_moment
     AND (SUBSTRING_INDEX(v_period, ',', -1) = '' OR SUBSTRING_INDEX(v_period, ',', -1) > v_moment);
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.WhStock_Get;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhStock_Get`(
  IN p_location_id INT,          -- склад или место; 0/NULL — все склады
  IN p_good_id     INT,          -- товар; 0/NULL — все
  IN p_datetime    DATETIME,     -- на момент (включительно); NULL или позже текущего — сейчас
  IN p_warehouse_ids TEXT)       -- только эти склады (Id через запятую; '' — ни одного); NULL — без ограничения
begin
-- ---------------------------------------------------------------------
-- Остатки товаров.
-- Результат 1 — по складам: Warehouse_Id, Warehouse_Name, товар, Stock_Qty
--   (наличие на момент), Reserved_Qty (занято на момент: брони и непринятые
--   отгрузки на другой склад), Free_Qty. Если запрошено место, а не склад,
--   наличие — по этому месту с вложенными, занятое и свободное — NULL.
-- Результат 2 — по узлам: Location_Id, ParentId, наименование, Is_Warehouse
--   (1 — собственный остаток склада, «Без места»), товар, Stock_Qty
--   (собственный, без вложенных).
-- Наличие — от подтверждённого остатка вперёд или назад (WhStock__NodeQty).
-- Занятое — строки документов, которые держали товар на этот момент
--   (WhDoc__IsReserved): по статусам заявок на бронь и отгрузок на другой склад.
--   От подтверждённых остатков не зависит.
-- Используется: WhDocumentRepository.ListStockAsync (форма остатков)
-- ---------------------------------------------------------------------
  DECLARE v_location INT DEFAULT NULLIF(p_location_id, 0);
  DECLARE v_good     INT DEFAULT NULLIF(p_good_id, 0);
  DECLARE v_dt       DATETIME DEFAULT LEAST(IFNULL(p_datetime, NOW()), NOW());
  DECLARE v_loc_type INT;

  SELECT l.location_type INTO v_loc_type FROM global_db.locations l WHERE l.location_id = v_location;

  DROP TEMPORARY TABLE IF EXISTS tmp_wh_stock;
  CREATE TEMPORARY TABLE tmp_wh_stock (
    Location_Id  INT NOT NULL,
    Warehouse_Id INT NULL,
    MGoodGroupId INT NOT NULL,
    Qty          DECIMAL(20,2) NOT NULL,
    PRIMARY KEY (Location_Id, MGoodGroupId));

  INSERT INTO tmp_wh_stock (Location_Id, Warehouse_Id, MGoodGroupId, Qty)
  SELECT k.Location_Id, global_db.Location__WarehouseId(loc.location_ids), k.MGoodGroupId,
         hubtrade.WhStock__NodeQty(k.Location_Id, k.MGoodGroupId, v_dt)
    FROM (SELECT DISTINCT Location_Id, MGoodGroupId FROM hubtrade.wh_operations
           UNION
          SELECT Location_Id, MGoodGroupId FROM hubtrade.wh_balance_register) k
    JOIN global_db.locations loc ON loc.location_id = k.Location_Id
   WHERE (v_location IS NULL OR FIND_IN_SET(v_location, loc.location_ids) > 0)
     AND (p_warehouse_ids IS NULL OR FIND_IN_SET(global_db.Location__WarehouseId(loc.location_ids), p_warehouse_ids) > 0)
     AND (v_good IS NULL OR k.MGoodGroupId = v_good);

  -- занято (по складам)
  DROP TEMPORARY TABLE IF EXISTS tmp_wh_reserved;
  CREATE TEMPORARY TABLE tmp_wh_reserved (
    Warehouse_Id INT NOT NULL,
    MGoodGroupId INT NOT NULL,
    Qty          DECIMAL(20,2) NOT NULL,
    PRIMARY KEY (Warehouse_Id, MGoodGroupId));
  IF v_location IS NULL OR v_loc_type < 3 THEN
    INSERT INTO tmp_wh_reserved (Warehouse_Id, MGoodGroupId, Qty)
    SELECT x.LocationFrom_Id, l.MGoodGroupId, SUM(l.WhDocLine_Qty)
      FROM (SELECT r.Doc_Id, r.LocationFrom_Id
              FROM (SELECT dt.DocumentType_Id, hubtrade.WhDoc__BaseCode(dt.DocumentType_Id) AS Base_Code
                      FROM hubtrade.documenttypes dt) b
              JOIN hubtrade.doc_registry r ON r.DocumentType_Id = b.DocumentType_Id
              JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
              JOIN hubtrade.wh_documents d ON d.WhDocument_Id = r.Doc_Id
              JOIN global_db.locations loc ON loc.location_id = r.LocationFrom_Id
             WHERE (v_location IS NULL OR FIND_IN_SET(v_location, loc.location_ids) > 0)
               AND (p_warehouse_ids IS NULL OR FIND_IN_SET(global_db.Location__WarehouseId(loc.location_ids), p_warehouse_ids) > 0)
               -- отбор для скорости: занимает сейчас или перестал занимать позже этого момента
               AND (b.Base_Code = 'Request_Reserve' AND (s.DocumentStatus_Code = 'EXECUTED' OR r.Status_Date > v_dt)
                 OR b.Base_Code = 'Order_TransferOut' AND (s.DocumentStatus_Code IN ('CONFIRMED', 'INPROCESS') OR r.Status_Date > v_dt))
               AND (d.Reserve_Date_To IS NULL OR d.Reserve_Date_To >= DATE(v_dt))
               AND hubtrade.WhDoc__IsReserved(r.Doc_Id, v_dt) = 1) x
      JOIN hubtrade.wh_document_lines l ON l.WhDocument_Id = x.Doc_Id
      JOIN global_db.rfr_goods_tree g ON g.MGoodGroupId = l.MGoodGroupId
     WHERE IFNULL(g.IsService, 0) = 0
       AND (v_good IS NULL OR l.MGoodGroupId = v_good)
     GROUP BY x.LocationFrom_Id, l.MGoodGroupId
    HAVING SUM(l.WhDocLine_Qty) <> 0;

    -- занятый товар, которого на складе не было вовсе
    INSERT IGNORE INTO tmp_wh_stock (Location_Id, Warehouse_Id, MGoodGroupId, Qty)
    SELECT v.Warehouse_Id, v.Warehouse_Id, v.MGoodGroupId, 0 FROM tmp_wh_reserved v;
  END IF;

  SELECT q.Warehouse_Id, w.location_name AS Warehouse_Name,
         q.MGoodGroupId, g.MCode AS Good_MCode, g.Name AS Good_Name,
         q.Stock_Qty,
         IF(v_loc_type = 3, NULL, IFNULL(v.Qty, 0))               AS Reserved_Qty,
         IF(v_loc_type = 3, NULL, q.Stock_Qty - IFNULL(v.Qty, 0)) AS Free_Qty
    FROM (SELECT t.Warehouse_Id, t.MGoodGroupId, SUM(t.Qty) AS Stock_Qty
            FROM tmp_wh_stock t
           GROUP BY t.Warehouse_Id, t.MGoodGroupId) q
    LEFT JOIN global_db.locations w ON w.location_id = q.Warehouse_Id
    LEFT JOIN global_db.rfr_goods_tree g ON g.MGoodGroupId = q.MGoodGroupId
    LEFT JOIN tmp_wh_reserved v ON v.Warehouse_Id = q.Warehouse_Id AND v.MGoodGroupId = q.MGoodGroupId
   ORDER BY w.location_name, g.MCode, q.MGoodGroupId;

  SELECT t.Location_Id, l.location_ParentId AS ParentId, l.location_name AS Location_Name,
         (l.location_type = 2) AS Is_Warehouse, t.Warehouse_Id, t.MGoodGroupId, t.Qty AS Stock_Qty
    FROM tmp_wh_stock t
    JOIN global_db.locations l ON l.location_id = t.Location_Id
   WHERE t.Qty <> 0
   ORDER BY l.location_names, t.MGoodGroupId;

  DROP TEMPORARY TABLE IF EXISTS tmp_wh_stock;
  DROP TEMPORARY TABLE IF EXISTS tmp_wh_reserved;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.WhStock_Turnover;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhStock_Turnover`(
  IN p_location_id INT,          -- склад или место с вложенными; 0/NULL — все склады
  IN p_from        DATETIME,     -- начало периода (включительно); NULL — с самого начала
  IN p_to          DATETIME,     -- конец периода (включительно); NULL или позже текущего — сейчас
  IN p_warehouse_ids TEXT,       -- только эти склады (Id через запятую; '' — ни одного); NULL — без ограничения
  IN p_by_location TINYINT)      -- 1 — по каждому складу и месту отдельно
begin
-- ---------------------------------------------------------------------
-- Обороты товаров за период: Location_Id (0, если не p_by_location), MGoodGroupId, Income_Qty (приход),
-- Outcome_Qty (расход, положительное число).
--   * Строки одного документа по товару сворачиваются: перемещение внутри
--     выбранного склада (или места с вложенными) — не приход и не расход.
--     Перемещение между складами — два документа: по «всем складам» оно даёт
--     и расход, и приход.
--   * Брони в обороты не входят (Operation_Qty = 0).
--   * Остаток на конец = остаток на начало + приход − расход; остатки —
--     WhStock_Get.
-- Используется: WhDocumentRepository.ListStockAsync (форма остатков)
-- ---------------------------------------------------------------------
  DECLARE v_location INT DEFAULT NULLIF(p_location_id, 0);
  DECLARE v_to       DATETIME DEFAULT LEAST(IFNULL(p_to, NOW()), NOW());

  SELECT x.Location_Id, x.MGoodGroupId,
         SUM(IF(x.Qty > 0, x.Qty, 0))  AS Income_Qty,
         SUM(IF(x.Qty < 0, -x.Qty, 0)) AS Outcome_Qty
    FROM (SELECT o.Doc_Id, o.Location_Id, o.MGoodGroupId, SUM(o.Operation_Qty) AS Qty
            FROM (SELECT p.Doc_Id, IF(p_by_location = 1, p.Location_Id, 0) AS Location_Id, p.MGoodGroupId, p.Operation_Qty
                    FROM hubtrade.wh_operations p
                    JOIN global_db.locations loc ON loc.location_id = p.Location_Id
                   WHERE p.Operation_Qty <> 0
                     AND p.Operation_DateTime <= v_to
                     AND (p_from IS NULL OR p.Operation_DateTime >= p_from)
                     AND (v_location IS NULL OR FIND_IN_SET(v_location, loc.location_ids) > 0)
                     AND (p_warehouse_ids IS NULL OR FIND_IN_SET(global_db.Location__WarehouseId(loc.location_ids), p_warehouse_ids) > 0)) o
           GROUP BY o.Doc_Id, o.Location_Id, o.MGoodGroupId
          HAVING SUM(o.Operation_Qty) <> 0) x
   GROUP BY x.Location_Id, x.MGoodGroupId;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.WhStock_Operations;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhStock_Operations`(
  IN p_location_id   INT,        -- склад или место с вложенными; 0/NULL — все склады
  IN p_good_id       INT,
  IN p_from          DATETIME,   -- начало периода (включительно); NULL — с начала учёта
  IN p_to            DATETIME,   -- конец периода (включительно); NULL или позже текущего — сейчас
  IN p_warehouse_ids TEXT)       -- только эти склады (Id через запятую; '' — ни одного); NULL — без ограничения
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Из чего сложилась строка формы остатков: операции и брони одного товара.
-- Результат 1 — операции за период, по дате: Operation_Id, Operation_DateTime,
--   Qty (приход +, расход −), место, документ, контрагент, кто провёл.
--   Перемещение внутри выбранного склада не показывается: в обороты оно не
--   входит (WhStock_Turnover). Чтобы увидеть его, выбирают место.
-- Результат 2 — документы, которые занимали товар в этот период (брони и
--   непринятые отгрузки на другой склад): Qty, Date_From, Date_To (NULL — не
--   закончилась), Is_Begin и Is_End — занимал на начало и на конец периода.
--   У места хранения пусто: бронь ведётся по складу.
-- Использует: WhDoc__ReservePeriod
-- Используется: WhDocumentRepository.ListStockOperationsAsync
-- ---------------------------------------------------------------------
  DECLARE v_location INT DEFAULT NULLIF(p_location_id, 0);
  DECLARE v_to       DATETIME DEFAULT LEAST(IFNULL(p_to, NOW()), NOW());
  DECLARE v_begin    DATETIME DEFAULT p_from - INTERVAL 1 SECOND;       -- момент остатка на начало
  DECLARE v_loc_type INT;

  SET v_loc_type = (SELECT l.location_type FROM global_db.locations l WHERE l.location_id = v_location);

  WITH ops AS (
    SELECT o.Operation_Id, o.Doc_Id, o.Operation_DateTime, o.Operation_Qty, o.create_by,
           loc.location_name, global_db.Location__WarehouseId(loc.location_ids) AS Warehouse_Id, loc.location_type
      FROM hubtrade.wh_operations o
      JOIN global_db.locations loc ON loc.location_id = o.Location_Id
     WHERE o.MGoodGroupId = p_good_id
       AND o.Operation_Qty <> 0
       AND o.Operation_DateTime <= v_to
       AND (p_from IS NULL OR o.Operation_DateTime >= p_from)
       AND (v_location IS NULL OR FIND_IN_SET(v_location, loc.location_ids) > 0)
       AND (p_warehouse_ids IS NULL OR FIND_IN_SET(global_db.Location__WarehouseId(loc.location_ids), p_warehouse_ids) > 0)
  )
  SELECT o.Operation_Id, o.Operation_DateTime, o.Operation_Qty AS Qty, o.create_by AS User_By,
         w.location_name AS Warehouse_Name, IF(o.location_type = 3, o.location_name, NULL) AS Place_Name,
         o.Doc_Id,
         r.Doc_Number, v.DocumentType_Id, v.DocumentType_Code, v.DocumentType_Name, v.DocumentType_Form,
         s.DocumentStatus_Name,
         IF(o.Operation_Qty > 0, cf.MCODE_SUBJ, ct.MCODE_SUBJ) AS Contragent_Name
    FROM ops o
    JOIN hubtrade.doc_registry r ON r.Doc_Id = o.Doc_Id
    JOIN hubtrade.documenttypes v ON v.DocumentType_Id = r.DocumentType_Id
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
    LEFT JOIN global_db.locations w ON w.location_id = o.Warehouse_Id
    LEFT JOIN global_db.m_subject cf ON cf.ID_M_SUBJ = r.ContragentFrom_Id
    LEFT JOIN global_db.m_subject ct ON ct.ID_M_SUBJ = r.ContragentTo_Id
   WHERE o.Doc_Id NOT IN (SELECT z.Doc_Id FROM (SELECT x.Doc_Id FROM ops x GROUP BY x.Doc_Id HAVING SUM(x.Operation_Qty) = 0) z)
   ORDER BY o.Operation_DateTime, o.Operation_Id;

  SELECT b.Doc_Id, b.Qty, b.Date_From, b.Date_To,
         IFNULL(b.Date_From <= v_begin AND (b.Date_To IS NULL OR b.Date_To > v_begin), 0) AS Is_Begin,
         (b.Date_From <= v_to AND (b.Date_To IS NULL OR b.Date_To > v_to))                AS Is_End,
         w.location_name AS Warehouse_Name,
         r.Doc_Number, v.DocumentType_Id, v.DocumentType_Code, v.DocumentType_Name, v.DocumentType_Form,
         s.DocumentStatus_Name,
         ct.MCODE_SUBJ AS Contragent_Name, r.create_by AS User_By
    FROM (SELECT p.Doc_Id, p.Qty, CAST(SUBSTRING_INDEX(p.Period, ',', 1) AS DATETIME) AS Date_From,
                 IF(CHAR_LENGTH(p.Period) < 39, NULL, CAST(SUBSTRING_INDEX(p.Period, ',', -1) AS DATETIME)) AS Date_To
            FROM (SELECT d.Doc_Id, d.Qty, hubtrade.WhDoc__ReservePeriod(d.Doc_Id) AS Period
                    FROM (SELECT l.WhDocument_Id AS Doc_Id, SUM(l.WhDocLine_Qty) AS Qty
                            FROM hubtrade.wh_document_lines l
                            JOIN hubtrade.doc_registry rr ON rr.Doc_Id = l.WhDocument_Id
                            JOIN global_db.locations loc ON loc.location_id = rr.LocationFrom_Id
                           WHERE l.MGoodGroupId = p_good_id
                             AND IFNULL(v_loc_type, 0) < 3
                             AND (v_location IS NULL OR FIND_IN_SET(v_location, loc.location_ids) > 0)
                             AND (p_warehouse_ids IS NULL OR FIND_IN_SET(global_db.Location__WarehouseId(loc.location_ids), p_warehouse_ids) > 0)
                           GROUP BY l.WhDocument_Id
                          HAVING SUM(l.WhDocLine_Qty) <> 0) d) p
           WHERE p.Period IS NOT NULL) b
    JOIN hubtrade.doc_registry r ON r.Doc_Id = b.Doc_Id
    JOIN hubtrade.documenttypes v ON v.DocumentType_Id = r.DocumentType_Id
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
    LEFT JOIN global_db.locations w ON w.location_id = r.LocationFrom_Id
    LEFT JOIN global_db.m_subject ct ON ct.ID_M_SUBJ = r.ContragentTo_Id
   WHERE b.Date_From <= v_to
     AND (b.Date_To IS NULL OR v_begin IS NULL OR b.Date_To > v_begin)
   ORDER BY b.Date_From, b.Doc_Id;
END$$
DELIMITER ;

-- Проверка: должно быть 6
SELECT COUNT(*) AS routines_ready
  FROM information_schema.ROUTINES
 WHERE ROUTINE_SCHEMA = 'hubtrade'
   AND ROUTINE_NAME IN ('GetAllowedWarehouses', 'WhDoc__ReservePeriod', 'WhDoc__IsReserved', 'WhStock_Get', 'WhStock_Turnover', 'WhStock_Operations');
