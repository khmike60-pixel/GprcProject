-- 84. Бронь считается по статусам документов, а не из операций.
--     * WhDoc__IsReserved (новая) — держит ли документ товар на указанный момент:
--       заявка на бронь — пока «Исполнена» и идёт срок, отгрузка на другой склад —
--       с подтверждения до приёма, отказа или отмены.
--     * WhStock_Get, WhStock__Reserved — занятое через WhDoc__IsReserved.
--     * WhDoc__Post, WhDoc__OnStatus — операций брони больше нет.
--     * WhStock_Transfer — только комментарий.
--     В конце удаляются прежние операции брони (Operation_Qty = 0): они больше не
--     используются. Операции наличия не меняются. Поле Reserve_Qty остаётся
--     в таблице, в нём всегда 0. Таблицы и триггеры не меняются.
--     Выполнять после 83. Можно повторять.

DROP FUNCTION IF EXISTS hubtrade.WhDoc__IsReserved;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`WhDoc__IsReserved`(
  p_doc_id   INT,
  p_datetime DATETIME) RETURNS tinyint(1)
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: 1, если документ держит товар занятым на складе-отправителе на
-- момент p_datetime. Определяется по статусам документа и их истории:
--   * Заявка на бронь — пока она в EXECUTED и идёт срок: начало — дата статуса,
--     но не раньше начала срока; окончание — день после срока, а если бронь
--     снята раньше — дата нового статуса. Снята отгрузкой, у которой фактическая
--     дата раньше, — эта дата.
--   * Отгрузка на другой склад — с подтверждения до приёма, отказа или отмены.
--   * Документ в DRAFT ничего не занимает, прочие документы — тоже.
-- Используется: WhStock__Reserved, WhStock_Get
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
    RETURN 0;
  END IF;

  IF v_base = 'Request_Reserve' THEN
    SET v_from = (SELECT d.Reserve_Date_From FROM hubtrade.wh_documents d WHERE d.WhDocument_Id = p_doc_id);
    SET v_to   = (SELECT d.Reserve_Date_To   FROM hubtrade.wh_documents d WHERE d.WhDocument_Id = p_doc_id);
    IF DATE(p_datetime) < v_from OR DATE(p_datetime) > v_to THEN
      RETURN 0;
    END IF;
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
  IF v_start IS NULL OR v_start > p_datetime THEN
    RETURN 0;
  END IF;
  SET v_end = (SELECT h.Status_Date
                 FROM hubtrade.document_status_history h
                 JOIN hubtrade.documentstatuses t ON t.DocumentStatus_Id = h.To_Status_Id
                WHERE h.Doc_Id = p_doc_id AND h.History_Id > v_start_id
                  AND FIND_IN_SET(t.DocumentStatus_Code, v_active) = 0
                ORDER BY h.History_Id
                LIMIT 1);
  IF v_end IS NOT NULL AND v_base = 'Request_Reserve' THEN
    SET v_ship = (SELECT MIN(d.WhDocument_DateFact)
                    FROM hubtrade.doc_registry r
                    JOIN hubtrade.wh_documents d ON d.WhDocument_Id = r.Doc_Id
                    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
                   WHERE r.Basis_Id = p_doc_id
                     AND s.DocumentStatus_Code = 'EXECUTED'
                     AND hubtrade.WhDoc__BaseCode(r.DocumentType_Id) = 'Request_Shipment');
    SET v_end = LEAST(v_end, IFNULL(v_ship, v_end));
  END IF;
  RETURN IFNULL(v_end > p_datetime, 1);
END$$
DELIMITER ;

DROP FUNCTION IF EXISTS hubtrade.WhStock__Reserved;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`WhStock__Reserved`(
  p_warehouse_id INT,
  p_good_id      INT,
  p_exclude_ids  VARCHAR(100)) RETURNS decimal(20,2)
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: занятое количество товара на складе сейчас — строки документов,
-- которые держат товар (WhDoc__IsReserved): брони и непринятые отгрузки на
-- другой склад.
--   p_exclude_ids — Id документов через запятую, которые не учитывать
--   (сам документ и его бронь); NULL — учитывать все.
-- Используется: WhDoc_CheckExecute
-- ---------------------------------------------------------------------
  DECLARE v_now DATETIME DEFAULT NOW();

  RETURN (
    SELECT IFNULL(SUM(l.WhDocLine_Qty), 0)
      FROM hubtrade.wh_document_lines l
      JOIN hubtrade.doc_registry r ON r.Doc_Id = l.WhDocument_Id
      JOIN hubtrade.wh_documents d ON d.WhDocument_Id = r.Doc_Id
      JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
     WHERE l.MGoodGroupId = p_good_id
       AND r.LocationFrom_Id = p_warehouse_id
       AND FIND_IN_SET(r.Doc_Id, IFNULL(p_exclude_ids, '')) = 0
       AND s.DocumentStatus_Code IN ('EXECUTED', 'CONFIRMED', 'INPROCESS')
       AND hubtrade.WhDoc__IsReserved(r.Doc_Id, v_now) = 1);
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.WhStock_Get;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhStock_Get`(
  IN p_location_id INT,          -- склад или место; 0/NULL — все склады
  IN p_good_id     INT,          -- товар; 0/NULL — все
  IN p_datetime    DATETIME)     -- на момент (включительно); NULL или позже текущего — сейчас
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

DROP PROCEDURE IF EXISTS hubtrade.WhDoc__Post;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDoc__Post`(
  IN p_doc_id  INT,
  IN p_check   TINYINT,      -- 1 — проверить наличие (проводит пользователь)
  IN p_user_id INT,
  IN p_user_by VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Служебная: приводит операции документа (wh_operations) в соответствие с
-- его статусом. Операция меняет наличие (Operation_Qty). Бронь операций не
-- даёт: она считается по статусам документов (WhDoc__IsReserved).
-- Наличие — только в EXECUTED:
--   * Расход со склада-отправителя: отгрузка, отгрузка на другой склад,
--     списание. Приход на склад-получатель: поступление, приём с другого
--     склада, оприходование. Перемещение внутри склада — расход с одного
--     места и приход на другое.
--   * Узел — место хранения строки, а если не указано — склад.
--   * Поступление, приём с другого склада и оприходование с пустым местом
--     приёмки в строке пользователь провести не может (услуги не проверяются).
--   * Дата операции — фактическая дата документа (WhDocument_DateFact, её
--     указывают в ордере на отгрузку и на поступление), а если не указана —
--     дата статуса EXECUTED.
--   * Дата операции не позже подтверждённых остатков, а записи об этом товаре
--     на этом узле в wh_balance_register нет — добавляется запись с нулём на
--     единую дату реестра: до неё товара там не было. Поэтому документ задним
--     числом меняет остатки только до своей даты. При откате запись остаётся.
-- Акт инвентаризации, услуги и нулевые количества операций не дают.
-- Для документа не складского вида ничего не делает.
--   * Своей транзакции нет.
-- Используется: WhDoc__OnStatus, Doc_RevertStatus
-- ---------------------------------------------------------------------
  DECLARE v_type     INT;
  DECLARE v_base     VARCHAR(100);
  DECLARE v_code     VARCHAR(30);
  DECLARE v_date     DATETIME;
  DECLARE v_loc_from INT;
  DECLARE v_loc_to   INT;
  DECLARE v_out      TINYINT DEFAULT 0;
  DECLARE v_in       TINYINT DEFAULT 0;
  DECLARE v_move     TINYINT DEFAULT 0;
  DECLARE v_reg_dt   DATETIME DEFAULT hubtrade.WhStock__ConfirmedAt();     -- до операций: перенос остатков ждёт

  SELECT r.DocumentType_Id, s.DocumentStatus_Code, IFNULL(d.WhDocument_DateFact, r.Status_Date), r.LocationFrom_Id, r.LocationTo_Id
    INTO v_type, v_code, v_date, v_loc_from, v_loc_to
    FROM hubtrade.doc_registry r
    JOIN hubtrade.wh_documents d ON d.WhDocument_Id = r.Doc_Id
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
   WHERE r.Doc_Id = p_doc_id;

  IF v_type IS NOT NULL THEN
    DELETE FROM hubtrade.wh_operations WHERE Doc_Id = p_doc_id;
    SET v_base = hubtrade.WhDoc__BaseCode(v_type);

    IF v_code = 'EXECUTED' THEN
      SET v_move = IFNULL(v_base = 'Order_Move', 0);
      SET v_out  = IFNULL(v_base IN ('Request_Shipment', 'Order_TransferOut', 'Order_WriteOff', 'Order_Move'), 0);
      SET v_in   = IFNULL(v_base IN ('Request_Input', 'Order_TransferIn', 'Order_Surplus', 'Order_Move'), 0);

      IF v_out = 1 AND v_loc_from IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указан склад отправителя: провести документ нельзя';
      END IF;
      IF v_in = 1 AND v_loc_to IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указан склад получателя: провести документ нельзя';
      END IF;
      IF p_check = 1 AND v_base IN ('Request_Input', 'Order_TransferIn', 'Order_Surplus')
         AND EXISTS (SELECT 1 FROM hubtrade.wh_document_lines l
                       JOIN global_db.rfr_goods_tree g ON g.MGoodGroupId = l.MGoodGroupId
                      WHERE l.WhDocument_Id = p_doc_id AND l.PlaceTo_Id IS NULL AND IFNULL(g.IsService, 0) = 0) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не во всех строках указано место приёмки: исполнить документ нельзя';
      END IF;
      IF v_move = 1 AND v_loc_from <> v_loc_to THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Перемещение внутри склада: склад должен быть один';
      END IF;
      IF v_move = 1 AND EXISTS (SELECT 1 FROM hubtrade.wh_document_lines l
                                 WHERE l.WhDocument_Id = p_doc_id
                                   AND IFNULL(l.PlaceFrom_Id, v_loc_from) = IFNULL(l.PlaceTo_Id, v_loc_to)) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Перемещение внутри склада: в каждой строке укажите разные места «откуда» и «куда»';
      END IF;

      -- одновременное проведение по одному складу — по очереди; до записи операций,
      -- иначе два проведения блокируют друг друга
      IF v_out = 1 THEN
        SELECT l.location_id INTO v_loc_from FROM global_db.locations l WHERE l.location_id = v_loc_from FOR UPDATE;
      END IF;

      IF v_out = 1 THEN
        INSERT INTO hubtrade.wh_operations
               (Doc_Id, WhDocLine_Id, Location_Id, MGoodGroupId, Operation_DateTime, Operation_Qty,
                create_at, create_by, create_userid)
        SELECT p_doc_id, l.WhDocLine_Id, IFNULL(l.PlaceFrom_Id, v_loc_from), l.MGoodGroupId, v_date, -l.WhDocLine_Qty,
               NOW(), p_user_by, NULLIF(p_user_id, 0)
          FROM hubtrade.wh_document_lines l
          JOIN global_db.rfr_goods_tree g ON g.MGoodGroupId = l.MGoodGroupId
         WHERE l.WhDocument_Id = p_doc_id AND l.WhDocLine_Qty <> 0 AND IFNULL(g.IsService, 0) = 0;
      END IF;
      IF v_in = 1 THEN
        INSERT INTO hubtrade.wh_operations
               (Doc_Id, WhDocLine_Id, Location_Id, MGoodGroupId, Operation_DateTime, Operation_Qty,
                create_at, create_by, create_userid)
        SELECT p_doc_id, l.WhDocLine_Id, IFNULL(l.PlaceTo_Id, v_loc_to), l.MGoodGroupId, v_date, l.WhDocLine_Qty,
               NOW(), p_user_by, NULLIF(p_user_id, 0)
          FROM hubtrade.wh_document_lines l
          JOIN global_db.rfr_goods_tree g ON g.MGoodGroupId = l.MGoodGroupId
         WHERE l.WhDocument_Id = p_doc_id AND l.WhDocLine_Qty <> 0 AND IFNULL(g.IsService, 0) = 0;
      END IF;

      IF v_date <= v_reg_dt THEN
        INSERT INTO hubtrade.wh_balance_register
               (Location_Id, MGoodGroupId, BalanceReg_DateTime, BalanceReg_Qty, BalanceReg_Sum, BalanceReg_Comment,
                create_at, create_by, create_userid)
        SELECT DISTINCT o.Location_Id, o.MGoodGroupId, v_reg_dt, 0, 0, CONCAT('Документ задним числом, Id ', p_doc_id),
               NOW(), p_user_by, NULLIF(p_user_id, 0)
          FROM hubtrade.wh_operations o
         WHERE o.Doc_Id = p_doc_id AND o.Operation_Qty <> 0
           AND NOT EXISTS (SELECT 1 FROM hubtrade.wh_balance_register b
                            WHERE b.Location_Id = o.Location_Id AND b.MGoodGroupId = o.MGoodGroupId)
            ON DUPLICATE KEY UPDATE BalanceReg_Qty = hubtrade.wh_balance_register.BalanceReg_Qty;   -- уже добавил другой документ
      END IF;

      IF p_check = 1 AND v_out = 1 AND v_move = 0 THEN
        CALL hubtrade.WhDoc__CheckStock(p_doc_id, v_date, 1);
      END IF;
    END IF;
  END IF;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.WhDoc__OnStatus;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDoc__OnStatus`(
  IN p_doc_id      INT,
  IN p_type_id     INT,
  IN p_from_status INT,
  IN p_to_status   INT,
  IN p_date        DATETIME,
  IN p_reason      TEXT,
  IN p_is_revert   TINYINT,
  IN p_user_id     INT,
  IN p_user_by     VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Обработчик смены статуса складского документа (вид WH).
--   * Ордера (представления): Doc__SyncViews — выдача при DRAFT → CONFIRMED,
--     снятие при возврате в DRAFT (и при откате в DRAFT).
--   * Поступление или оприходование вышло из черновика: в строках без места
--     приёмки ставится склад получателя (у приёма с другого склада — при
--     создании, WhDoc__CreateTransferIn).
--   * Операции (wh_operations): WhDoc__Post — наличие по статусу документа;
--     при проведении пользователем проверяется наличие. Бронь — только статус
--     (WhDoc__IsReserved).
--   * Возврат в DRAFT (и откат в него): фактическая дата очищается — ордер
--     снят, при новой выдаче её указывают заново.
--   * Только при смене статуса пользователем (не при откате: связанные
--     документы откатывает Doc_RevertStatus):
--     - «Отгрузка на другой склад» в CONFIRMED (из DRAFT) — создаётся
--       «Прием с другого склада» (WhDoc__CreateTransferIn);
--     - «Отгрузка на другой склад» из категории CONFIRMED в DRAFT /
--       CANCELLED — ожидающая приемка → CANCELLED (системой);
--     - «Прием с другого склада» в EXECUTED / REJECTED — отгрузка-основание
--       → тот же базовый статус (системой, с той же датой и причиной), и её
--       операции (без проверки наличия: товар уже отправлен);
--     - «Отгрузка на другой склад» в CONFIRMED — проверяется наличие;
--     - отгрузка в EXECUTED, созданная из брони (Basis_Id), — бронь целиком
--       → CANCELLED (системой, с причиной). Дата — не раньше даты брони.
-- Используется: Doc__OnStatus
-- ---------------------------------------------------------------------
  DECLARE v_type_code VARCHAR(100);
  DECLARE v_from_code VARCHAR(30);
  DECLARE v_to_code   VARCHAR(30);
  DECLARE v_basis_id  INT;
  DECLARE v_basis_type INT;
  DECLARE v_in_type   INT;
  DECLARE v_in_id     INT;
  DECLARE v_target    INT;
  DECLARE v_basis_code VARCHAR(30);
  DECLARE v_basis_date DATETIME;
  DECLARE v_number    VARCHAR(255);

  SET v_type_code = hubtrade.WhDoc__BaseCode(p_type_id);
  SELECT s.DocumentStatus_Code INTO v_from_code FROM hubtrade.documentstatuses s WHERE s.DocumentStatus_Id = p_from_status;
  SELECT s.DocumentStatus_Code INTO v_to_code   FROM hubtrade.documentstatuses s WHERE s.DocumentStatus_Id = p_to_status;

  CALL hubtrade.Doc__SyncViews(p_doc_id, v_from_code, v_to_code, p_date, p_user_id, p_user_by);

  IF v_to_code = 'DRAFT' THEN
    UPDATE hubtrade.wh_documents d SET d.WhDocument_DateFact = NULL
     WHERE d.WhDocument_Id = p_doc_id AND d.WhDocument_DateFact IS NOT NULL;
  END IF;

  IF IFNULL(p_is_revert, 0) = 0 AND v_type_code IN ('Request_Input', 'Order_TransferIn', 'Order_Surplus')
     AND v_from_code = 'DRAFT' AND v_to_code IN ('CONFIRMED', 'INPROCESS', 'EXECUTED') THEN
    UPDATE hubtrade.wh_document_lines l
      JOIN hubtrade.doc_registry r ON r.Doc_Id = l.WhDocument_Id
       SET l.PlaceTo_Id = r.LocationTo_Id
     WHERE l.WhDocument_Id = p_doc_id AND l.PlaceTo_Id IS NULL;
  END IF;

  CALL hubtrade.WhDoc__Post(p_doc_id, IF(IFNULL(p_is_revert, 0) = 0, 1, 0), p_user_id, p_user_by);

  IF IFNULL(p_is_revert, 0) = 0 THEN
    IF v_type_code = 'Order_TransferOut' THEN
      IF v_to_code = 'CONFIRMED' AND v_from_code = 'DRAFT' THEN
        CALL hubtrade.WhDoc__CheckStock(p_doc_id, p_date, 0);
        CALL hubtrade.WhDoc__CreateTransferIn(p_doc_id, p_date, p_user_id, p_user_by, v_in_id);
      ELSEIF v_from_code = 'CONFIRMED' AND v_to_code IN ('DRAFT', 'CANCELLED') THEN
        SELECT t.DocumentType_Id INTO v_in_type
          FROM hubtrade.documenttypes t WHERE t.DocumentType_Code = 'Order_TransferIn';
        SELECT MIN(r.Doc_Id) INTO v_in_id
          FROM hubtrade.doc_registry r
          JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
         WHERE r.Basis_Id = p_doc_id AND r.DocumentType_Id = v_in_type AND s.DocumentStatus_Code = 'CONFIRMED';
        IF v_in_id IS NOT NULL THEN
          CALL hubtrade.Doc__ApplyStatus(v_in_id, v_in_type, hubtrade.Doc__BaseStatusId(v_in_type, 'CANCELLED'),
                                         IF(v_to_code = 'DRAFT', NOW(), p_date),     -- дата черновика — дата документа
                                         NULL, 1, p_user_id, p_user_by);
        END IF;
      END IF;
    ELSEIF v_type_code = 'Order_TransferIn' AND v_to_code IN ('EXECUTED', 'REJECTED') THEN
      SELECT r.Basis_Id INTO v_basis_id FROM hubtrade.doc_registry r WHERE r.Doc_Id = p_doc_id;
      IF v_basis_id IS NOT NULL THEN
        SELECT r.DocumentType_Id INTO v_basis_type FROM hubtrade.doc_registry r WHERE r.Doc_Id = v_basis_id;
        SET v_target = hubtrade.Doc__BaseStatusId(v_basis_type, v_to_code);
        CALL hubtrade.Doc__ApplyStatus(v_basis_id, v_basis_type, v_target, p_date, p_reason, 1, p_user_id, p_user_by);
        CALL hubtrade.WhDoc__Post(v_basis_id, 0, p_user_id, p_user_by);
      END IF;
    ELSEIF v_type_code = 'Request_Shipment' AND v_to_code = 'EXECUTED' THEN
      SELECT r.Basis_Id, r.Doc_Number INTO v_basis_id, v_number FROM hubtrade.doc_registry r WHERE r.Doc_Id = p_doc_id;
      IF v_basis_id IS NOT NULL THEN
        SELECT r.DocumentType_Id, s.DocumentStatus_Code, r.Status_Date INTO v_basis_type, v_basis_code, v_basis_date
          FROM hubtrade.doc_registry r
          JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
         WHERE r.Doc_Id = v_basis_id;
        IF v_basis_code = 'EXECUTED' AND hubtrade.WhDoc__BaseCode(v_basis_type) = 'Request_Reserve' THEN
          CALL hubtrade.Doc__ApplyStatus(v_basis_id, v_basis_type, hubtrade.Doc__BaseStatusId(v_basis_type, 'CANCELLED'),
                                         GREATEST(p_date, v_basis_date),
                                         CONCAT('Отгружено по документу № ', IFNULL(v_number, p_doc_id)),
                                         1, p_user_id, p_user_by);
        END IF;
      END IF;
    END IF;
  END IF;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.WhStock_Transfer;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhStock_Transfer`(
  IN p_date    DATE,             -- день, на конец которого подтверждаются остатки
  IN p_user_id INT,
  IN p_user_by VARCHAR(50))
    MODIFIES SQL DATA
begin
-- =====================================================================
-- Перенос остатков: подтверждённые остатки (wh_balance_register) всех
-- складов и мест — на конец дня p_date (23:59:59).
--   * Остаток рассчитывается от прежнего подтверждённого, вперёд или назад
--     (WhStock__NodeQty). Записываются и нулевые.
--   * Прежние записи реестра удаляются, операции остаются.
--   * Записи нет у товара, которого до этой даты в месте не было. Если он
--     появится задним числом, нулевую запись добавит WhDoc__Post.
--   * Сумма (BalanceReg_Sum) не переносится: правила сумм ещё не заданы.
--   * Бронь не переносится: она считается по статусам документов.
--   * День — только прошедший: операции текущего ещё не закончены.
--   * Одна транзакция; проведение документов на это время ждёт. Второй
--     одновременный перенос — ошибка.
-- Результат: Confirmed_At, Previous_At (NULL — не было), Row_Count,
--   Negative_Count (отрицательных).
-- Зависит от: WhStock__NodeQty
-- Используется: WhDocumentRepository.TransferStockAsync
-- =====================================================================
  DECLARE v_dt    DATETIME DEFAULT CAST(CONCAT(p_date, ' 23:59:59') AS DATETIME);
  DECLARE v_old   DATETIME DEFAULT NULL;
  DECLARE v_dummy BIGINT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    DO RELEASE_LOCK('hubtrade.WhStock_Transfer');
    RESIGNAL;
  END;

  IF p_date IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указана дата переноса остатков';
  END IF;
  IF v_dt >= NOW() THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Перенести остатки можно только на прошедший день';
  END IF;
  IF IFNULL(GET_LOCK('hubtrade.WhStock_Transfer', 0), 0) <> 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Остатки уже переносит другой пользователь';
  END IF;

  START TRANSACTION;
  -- сначала реестр, затем операции — в том же порядке, что и WhDoc__Post;
  -- операции не меняются, пока считаются остатки
  SELECT MAX(b.BalanceReg_DateTime) INTO v_old FROM hubtrade.wh_balance_register b FOR UPDATE;
  SELECT COUNT(o.Operation_Qty) INTO v_dummy FROM hubtrade.wh_operations o FOR SHARE;

  DROP TEMPORARY TABLE IF EXISTS tmp_wh_transfer;
  CREATE TEMPORARY TABLE tmp_wh_transfer (
    Location_Id  INT NOT NULL,
    MGoodGroupId INT NOT NULL,
    Qty          DECIMAL(20,2) NOT NULL,
    PRIMARY KEY (Location_Id, MGoodGroupId));
  INSERT INTO tmp_wh_transfer (Location_Id, MGoodGroupId, Qty)
  SELECT k.Location_Id, k.MGoodGroupId, hubtrade.WhStock__NodeQty(k.Location_Id, k.MGoodGroupId, v_dt)
    FROM (SELECT o.Location_Id, o.MGoodGroupId
            FROM hubtrade.wh_operations o
           WHERE o.Operation_Qty <> 0 AND o.Operation_DateTime <= v_dt
           UNION
          SELECT b.Location_Id, b.MGoodGroupId FROM hubtrade.wh_balance_register b) k;

  DELETE FROM hubtrade.wh_balance_register;
  INSERT INTO hubtrade.wh_balance_register
         (Location_Id, MGoodGroupId, BalanceReg_DateTime, BalanceReg_Qty, BalanceReg_Comment, create_at, create_by, create_userid)
  SELECT t.Location_Id, t.MGoodGroupId, v_dt, t.Qty,
         IF(v_old IS NULL, 'Перенос остатков', CONCAT('Перенос остатков с ', DATE_FORMAT(v_old, '%d.%m.%Y'))),
         NOW(), p_user_by, NULLIF(p_user_id, 0)
    FROM tmp_wh_transfer t;
  COMMIT;
  DO RELEASE_LOCK('hubtrade.WhStock_Transfer');

  SELECT v_dt AS Confirmed_At, v_old AS Previous_At, COUNT(*) AS Row_Count, IFNULL(SUM(t.Qty < 0), 0) AS Negative_Count
    FROM tmp_wh_transfer t;
  DROP TEMPORARY TABLE IF EXISTS tmp_wh_transfer;
END$$
DELIMITER ;

DELETE FROM hubtrade.wh_operations WHERE Operation_Qty = 0 AND Reserve_Qty <> 0;

-- Проверка: должно быть 6 и 0
SELECT (SELECT COUNT(*) FROM information_schema.ROUTINES
         WHERE ROUTINE_SCHEMA = 'hubtrade'
           AND ROUTINE_NAME IN ('WhDoc__IsReserved', 'WhStock__Reserved', 'WhStock_Get', 'WhDoc__Post', 'WhDoc__OnStatus',
                                'WhStock_Transfer')) AS routines_ready,
       (SELECT COUNT(*) FROM hubtrade.wh_operations WHERE Reserve_Qty <> 0) AS reserve_operations;
