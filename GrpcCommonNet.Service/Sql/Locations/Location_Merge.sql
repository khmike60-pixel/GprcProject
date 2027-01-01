CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Location_Merge`(
  IN p_main_id INT,     -- основной склад или место: остаётся
  IN p_ids     TEXT)    -- объединяемые с ним (через запятую): удаляются
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Объединение складов (тип 2) или мест хранения (тип 3) — необратимо.
--   * Объединять можно только записи одного типа: склад со складом,
--     место с местом; места — только внутри одного склада; место нельзя
--     объединить со своим предком или потомком.
--   * Склады нельзя объединить, пока между ними есть незавершённые
--     документы (статус не EXECUTED / REJECTED / CANCELLED).
--   * Вложенные места объединяемой записи переходят к основной. Если у
--     основной уже есть место с тем же наименованием или кратким
--     обозначением — объединение отклоняется со списком повторов
--     (сначала переименуйте или объедините эти места).
--   * Ссылки на объединяемую запись во всех таблицах (документы, остатки,
--     бухгалтерия и т.д.) переводятся на основную
--     (UpdatePlacesForeignKeys); строки точек остатков
--     wh_balance_register на одну дату по одному товару складываются; если
--     точка есть только у одной записи, второй она рассчитывается.
--   * Объединяемая запись удаляется, пути пересчитываются.
-- Одна транзакция. Результат: строка основной записи.
-- Зависит от: hubtrade.WhStock__NodeQty
-- Используется: LocationRepository.MergeAsync
-- ---------------------------------------------------------------------
  DECLARE v_ids       TEXT DEFAULT REPLACE(IFNULL(p_ids, ''), ' ', '');
  DECLARE v_type      INT DEFAULT NULL;
  DECLARE v_main_name VARCHAR(250);
  DECLARE v_main_ids  VARCHAR(1000);
  DECLARE v_msg       VARCHAR(2000);
  DECLARE v_id        INT;
  DECLARE v_done      INT DEFAULT FALSE;
  DECLARE cur CURSOR FOR
    SELECT DISTINCT j.id
      FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
     WHERE j.id <> p_main_id;
  DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = TRUE;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  IF v_ids = '' OR v_ids NOT REGEXP '^[0-9]+(,[0-9]+)*$' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указаны объединяемые склады или места';
  END IF;

  SELECT l.location_type, l.location_name, l.location_ids INTO v_type, v_main_name, v_main_ids
    FROM global_db.locations l
   WHERE l.location_id = p_main_id;

  IF v_type IS NULL OR v_type NOT IN (2, 3) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Основная запись должна быть складом или местом хранения';
  END IF;

  -- Объединяемые: есть, того же типа
  SELECT CONCAT('Не найдены записи: ', GROUP_CONCAT(j.id)) INTO v_msg
    FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
    LEFT JOIN global_db.locations l ON l.location_id = j.id
   WHERE l.location_id IS NULL
  HAVING COUNT(*) > 0;
  IF v_msg IS NOT NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  SELECT CONCAT(IF(v_type = 2, 'Со складом можно объединить только склады: ', 'С местом можно объединить только места хранения: '),
                GROUP_CONCAT(CONCAT('«', l.location_name, '»') SEPARATOR ', ')) INTO v_msg
    FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
    JOIN global_db.locations l ON l.location_id = j.id
   WHERE l.location_type <> v_type
  HAVING COUNT(*) > 0;
  IF v_msg IS NOT NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  IF v_type = 3 THEN
    -- Места: один склад, не предок и не потомок основного
    SELECT CONCAT('Объединять можно только места одного склада: ',
                  GROUP_CONCAT(CONCAT('«', l.location_name, '»') SEPARATOR ', ')) INTO v_msg
      FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
      JOIN global_db.locations l ON l.location_id = j.id
     WHERE NOT (global_db.Location__WarehouseId(l.location_ids) <=> global_db.Location__WarehouseId(v_main_ids))
    HAVING COUNT(*) > 0;
    IF v_msg IS NOT NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;

    SELECT CONCAT('Место нельзя объединить со своим предком или потомком: ',
                  GROUP_CONCAT(CONCAT('«', l.location_name, '»') SEPARATOR ', ')) INTO v_msg
      FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
      JOIN global_db.locations l ON l.location_id = j.id
     WHERE l.location_id <> p_main_id
       AND (FIND_IN_SET(p_main_id, l.location_ids) > 0 OR FIND_IN_SET(l.location_id, v_main_ids) > 0)
    HAVING COUNT(*) > 0;
    IF v_msg IS NOT NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;
  ELSE
    -- Склады: нет незавершённых документов между ними
    SELECT CONCAT('Между складами есть незавершённые документы: ',
                  GROUP_CONCAT(CONCAT('№ ', IFNULL(d.Doc_Number, d.Doc_Id)) SEPARATOR ', '),
                  '. Исполните или отмените их') INTO v_msg
      FROM hubtrade.doc_registry d
      JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = d.DocumentStatus_Id
      JOIN JSON_TABLE(CONCAT('[', v_ids, ',', p_main_id, ']'), '$[*]' COLUMNS (id INT PATH '$')) a ON a.id = d.LocationFrom_Id
      JOIN JSON_TABLE(CONCAT('[', v_ids, ',', p_main_id, ']'), '$[*]' COLUMNS (id INT PATH '$')) b ON b.id = d.LocationTo_Id
     WHERE d.LocationFrom_Id <> d.LocationTo_Id
       AND s.DocumentStatus_Code NOT IN ('EXECUTED', 'REJECTED', 'CANCELLED')
    HAVING COUNT(*) > 0;
    IF v_msg IS NOT NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;
  END IF;

  -- Повторы наименований и КО среди вложенных мест после переноса
  SELECT CONCAT('У «', v_main_name, '» после объединения будут повторы мест: ',
                GROUP_CONCAT(DISTINCT CONCAT('«', c.location_name, '» (', IFNULL(c.location_code, ''), ')') SEPARATOR ', '),
                '. Сначала переименуйте или объедините эти места') INTO v_msg
    FROM global_db.locations c
    JOIN global_db.locations o
      ON o.location_id <> c.location_id
     AND o.location_type = 3
     AND (o.location_name = c.location_name OR o.location_code = c.location_code)
     AND (o.location_ParentId = p_main_id
          OR o.location_ParentId IN (SELECT j.id FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
                                      WHERE j.id <> p_main_id))
   WHERE c.location_type = 3
     AND c.location_ParentId IN (SELECT j.id FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
                                  WHERE j.id <> p_main_id)
  HAVING COUNT(*) > 0;
  IF v_msg IS NOT NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  START TRANSACTION;

  SET v_done = FALSE;          -- проверки выше (SELECT … INTO без строк) взводят обработчик NOT FOUND
  OPEN cur;
  merge_loop: LOOP
    FETCH cur INTO v_id;
    IF v_done THEN
      LEAVE merge_loop;
    END IF;

    -- Вложенные места — к основной записи
    UPDATE global_db.locations
       SET location_ParentId = p_main_id
     WHERE location_ParentId = v_id;

    -- Подтверждённый остаток есть только у одной из двух записей: второй — рассчитанный
    -- на ту же дату, иначе её операции до этой даты выпали бы из остатка
    INSERT INTO hubtrade.wh_balance_register
           (Location_Id, MGoodGroupId, BalanceReg_DateTime, BalanceReg_Qty, BalanceReg_Comment, create_at)
    SELECT n.Other_Id, n.MGoodGroupId, n.BalanceReg_DateTime, n.Qty, 'Объединение складов или мест', NOW()
      FROM (SELECT o.Other_Id, b.MGoodGroupId, b.BalanceReg_DateTime,
                   hubtrade.WhStock__NodeQty(o.Other_Id, b.MGoodGroupId, b.BalanceReg_DateTime) AS Qty
              FROM hubtrade.wh_balance_register b
              JOIN (SELECT p_main_id AS This_Id, v_id AS Other_Id
                     UNION ALL
                    SELECT v_id, p_main_id) o ON o.This_Id = b.Location_Id
              LEFT JOIN hubtrade.wh_balance_register x
                     ON x.Location_Id = o.Other_Id AND x.MGoodGroupId = b.MGoodGroupId
             WHERE x.BalanceReg_Id IS NULL) n;

    -- Точки остатков на одну дату по одному товару: складываем в строку основной
    UPDATE hubtrade.wh_balance_register m
      JOIN hubtrade.wh_balance_register x
        ON x.Location_Id = v_id
       AND x.MGoodGroupId = m.MGoodGroupId
       AND x.BalanceReg_DateTime = m.BalanceReg_DateTime
       SET m.BalanceReg_Qty = m.BalanceReg_Qty + x.BalanceReg_Qty,
           m.BalanceReg_Sum = m.BalanceReg_Sum + x.BalanceReg_Sum
     WHERE m.Location_Id = p_main_id;

    DELETE x
      FROM hubtrade.wh_balance_register x
      JOIN hubtrade.wh_balance_register m
        ON m.Location_Id = p_main_id
       AND m.MGoodGroupId = x.MGoodGroupId
       AND m.BalanceReg_DateTime = x.BalanceReg_DateTime
     WHERE x.Location_Id = v_id;

    -- Все ссылки (кроме дерева locations) — на основную запись
    CALL global_db.UpdatePlacesForeignKeys(p_main_id, v_id);

    DELETE FROM global_db.locations WHERE location_id = v_id;
  END LOOP;
  CLOSE cur;

  CALL global_db.Location__RebuildPaths(p_main_id);

  COMMIT;

  SELECT * FROM global_db.locations WHERE location_id = p_main_id;
END