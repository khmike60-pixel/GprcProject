CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocStatus_Transfer`(
  IN p_from_id    INT,         -- тип-источник
  IN p_to_ids     TEXT,        -- Id типов-получателей через запятую: '10,7'
  IN p_with_names TINYINT)     -- 1 — перенести и названия статусов
    MODIFIES SQL DATA
begin
-- =====================================================================
-- Перенос статусов и переходов типа документа в другие типы того же вида.
-- Одна транзакция: либо во все типы, либо ни в один.
--   * Базовые статусы сопоставляются по категории, дополнительные — по
--     категории и названию; недостающие создаются.
--   * Дополнительный статус получателя, которого нет в источнике,
--     удаляется. Если он стоит у документов или есть в истории, он
--     остаётся последним по порядку и без переходов.
--   * Порядок статусов — как в источнике.
--   * Переходы из формы получателя заменяются полностью, вместе с системными.
--   * Документы, их статусы и история не меняются. Переходы и названия
--     представлений (ордеров) получателя тоже: у них свои.
--   * Источник и получатель — не представление; проверенный или
--     утверждённый получатель не меняется (DocType__Changed).
-- Результат: строка на каждый получатель — DocumentType_Id,
-- DocumentType_Name, Created, Deleted, Kept (названия оставшихся лишних
-- статусов через запятую или NULL).
-- Зависит от: DocType__Changed
-- Используется: DocumentStatusRepository.TransferAsync
-- =====================================================================
  DECLARE v_ids     TEXT DEFAULT REPLACE(IFNULL(p_to_ids, ''), ' ', '');
  DECLARE v_found   INT DEFAULT 0;
  DECLARE v_kind    VARCHAR(20) DEFAULT NULL;
  DECLARE v_msg     VARCHAR(128) DEFAULT NULL;
  DECLARE v_type    INT;
  DECLARE v_max     INT;
  DECLARE v_created INT;
  DECLARE v_deleted INT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SET @ht_installer = NULL;
    RESIGNAL;
  END;

  IF v_ids NOT REGEXP '^[0-9]+(,[0-9]+)*$' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не выбраны типы, в которые переносятся статусы';
  END IF;

  START TRANSACTION;
  SELECT COUNT(*), MAX(t.Doc_Kind) INTO v_found, v_kind
    FROM hubtrade.documenttypes t
   WHERE t.DocumentType_Id = p_from_id AND t.Base_Type_Id IS NULL;
  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Тип-источник не найден или это представление без своих статусов';
  END IF;

  SELECT CONCAT('В тип «', LEFT(t.DocumentType_Name, 50), '» перенести нельзя: ',
                CASE WHEN t.DocumentType_Id = p_from_id THEN 'это источник'
                     WHEN t.Base_Type_Id IS NOT NULL THEN 'это представление'
                     ELSE 'другой вид документа' END) INTO v_msg
    FROM hubtrade.documenttypes t
   WHERE FIND_IN_SET(t.DocumentType_Id, v_ids) > 0
     AND (t.DocumentType_Id = p_from_id OR t.Base_Type_Id IS NOT NULL OR NOT (t.Doc_Kind <=> v_kind))
   ORDER BY t.DocumentType_Id
   LIMIT 1;
  IF v_msg IS NOT NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  DROP TEMPORARY TABLE IF EXISTS tmp_status_map, tmp_status_map_to, tmp_status_result;
  CREATE TEMPORARY TABLE tmp_status_map    (src_id INT PRIMARY KEY, dst_id INT NOT NULL);
  CREATE TEMPORARY TABLE tmp_status_map_to (src_id INT PRIMARY KEY, dst_id INT NOT NULL);
  CREATE TEMPORARY TABLE tmp_status_result (type_id INT PRIMARY KEY, created INT NOT NULL, deleted INT NOT NULL, kept TEXT);

  SELECT MIN(t.DocumentType_Id) INTO v_type
    FROM hubtrade.documenttypes t WHERE FIND_IN_SET(t.DocumentType_Id, v_ids) > 0;
  IF v_type IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Типы, в которые переносятся статусы, не найдены';
  END IF;

  WHILE v_type IS NOT NULL DO
    CALL hubtrade.DocType__Changed(v_type);

    DELETE FROM tmp_status_map;
    INSERT INTO tmp_status_map (src_id, dst_id)
    SELECT a.id, b.id
      FROM (SELECT s.DocumentStatus_Id AS id, s.DocumentStatus_Code AS code, s.Is_Base AS base,
                   IF(s.Is_Base = 1, '', s.DocumentStatus_Name) AS name,
                   ROW_NUMBER() OVER (PARTITION BY s.DocumentStatus_Code, s.Is_Base, IF(s.Is_Base = 1, '', s.DocumentStatus_Name)
                                      ORDER BY s.DocumentStatus_Order) AS rn
              FROM hubtrade.documentstatuses s WHERE s.DocumentType_id = p_from_id) a
      JOIN (SELECT s.DocumentStatus_Id AS id, s.DocumentStatus_Code AS code, s.Is_Base AS base,
                   IF(s.Is_Base = 1, '', s.DocumentStatus_Name) AS name,
                   ROW_NUMBER() OVER (PARTITION BY s.DocumentStatus_Code, s.Is_Base, IF(s.Is_Base = 1, '', s.DocumentStatus_Name)
                                      ORDER BY s.DocumentStatus_Order) AS rn
              FROM hubtrade.documentstatuses s WHERE s.DocumentType_id = v_type) b
        ON b.code = a.code AND b.base = a.base AND b.name = a.name AND b.rn = a.rn;

    -- лишние дополнительные статусы, которых нет ни у документов, ни в истории
    DELETE s FROM hubtrade.documentstatuses s
      LEFT JOIN tmp_status_map m ON m.dst_id = s.DocumentStatus_Id
     WHERE s.DocumentType_id = v_type AND s.Is_Base = 0 AND m.dst_id IS NULL
       AND NOT EXISTS (SELECT 1 FROM hubtrade.doc_registry r WHERE r.DocumentStatus_Id = s.DocumentStatus_Id)
       AND NOT EXISTS (SELECT 1 FROM hubtrade.document_status_history h
                        WHERE h.From_Status_Id = s.DocumentStatus_Id OR h.To_Status_Id = s.DocumentStatus_Id);
    SET v_deleted = ROW_COUNT();

    -- порядок уникален в типе: сначала все статусы сдвигаются, потом встают на места;
    -- триггер запрещает менять порядок — в обход
    SET @ht_installer = 1;
    UPDATE hubtrade.documentstatuses s
       SET s.DocumentStatus_Order = s.DocumentStatus_Order + 1000000
     WHERE s.DocumentType_id = v_type
     ORDER BY s.DocumentStatus_Order DESC;
    UPDATE hubtrade.documentstatuses s
      JOIN tmp_status_map m ON m.dst_id = s.DocumentStatus_Id
      JOIN hubtrade.documentstatuses f ON f.DocumentStatus_Id = m.src_id
       SET s.DocumentStatus_Order = f.DocumentStatus_Order;

    INSERT INTO hubtrade.documentstatuses
      (DocumentType_id, DocumentStatus_Code, Is_Base, DocumentStatus_Name, DocumentStatus_Short, DocumentStatus_Order)
    SELECT v_type, f.DocumentStatus_Code, f.Is_Base, f.DocumentStatus_Name, f.DocumentStatus_Short, f.DocumentStatus_Order
      FROM hubtrade.documentstatuses f
      LEFT JOIN tmp_status_map m ON m.src_id = f.DocumentStatus_Id
     WHERE f.DocumentType_id = p_from_id AND m.src_id IS NULL;
    SET v_created = ROW_COUNT();

    -- оставшиеся лишние — в конец
    SELECT MAX(f.DocumentStatus_Order) INTO v_max
      FROM hubtrade.documentstatuses f WHERE f.DocumentType_id = p_from_id;
    UPDATE hubtrade.documentstatuses s
      JOIN (SELECT k.DocumentStatus_Id AS id, ROW_NUMBER() OVER (ORDER BY k.DocumentStatus_Order) AS rn
              FROM hubtrade.documentstatuses k
             WHERE k.DocumentType_id = v_type AND k.DocumentStatus_Order >= 1000000) x ON x.id = s.DocumentStatus_Id
       SET s.DocumentStatus_Order = v_max + 10 * x.rn;
    SET @ht_installer = NULL;

    -- соответствие вместе с созданными
    DELETE FROM tmp_status_map;
    INSERT INTO tmp_status_map (src_id, dst_id)
    SELECT a.id, b.id
      FROM (SELECT s.DocumentStatus_Id AS id, s.DocumentStatus_Code AS code, s.Is_Base AS base,
                   IF(s.Is_Base = 1, '', s.DocumentStatus_Name) AS name,
                   ROW_NUMBER() OVER (PARTITION BY s.DocumentStatus_Code, s.Is_Base, IF(s.Is_Base = 1, '', s.DocumentStatus_Name)
                                      ORDER BY s.DocumentStatus_Order) AS rn
              FROM hubtrade.documentstatuses s WHERE s.DocumentType_id = p_from_id) a
      JOIN (SELECT s.DocumentStatus_Id AS id, s.DocumentStatus_Code AS code, s.Is_Base AS base,
                   IF(s.Is_Base = 1, '', s.DocumentStatus_Name) AS name,
                   ROW_NUMBER() OVER (PARTITION BY s.DocumentStatus_Code, s.Is_Base, IF(s.Is_Base = 1, '', s.DocumentStatus_Name)
                                      ORDER BY s.DocumentStatus_Order) AS rn
              FROM hubtrade.documentstatuses s WHERE s.DocumentType_id = v_type) b
        ON b.code = a.code AND b.base = a.base AND b.name = a.name AND b.rn = a.rn;
    DELETE FROM tmp_status_map_to;
    INSERT INTO tmp_status_map_to SELECT m.src_id, m.dst_id FROM tmp_status_map m;

    IF IFNULL(p_with_names, 0) <> 0 THEN
      UPDATE hubtrade.documentstatuses s
        JOIN tmp_status_map m ON m.dst_id = s.DocumentStatus_Id
        JOIN hubtrade.documentstatuses f ON f.DocumentStatus_Id = m.src_id
         SET s.DocumentStatus_Name  = f.DocumentStatus_Name,
             s.DocumentStatus_Short = f.DocumentStatus_Short;
    END IF;

    DELETE FROM hubtrade.documentstatus_transitions WHERE View_Type_Id = v_type;
    INSERT INTO hubtrade.documentstatus_transitions (View_Type_Id, FromStatus_Id, ToStatus_Id, Is_System)
    SELECT v_type, a.dst_id, b.dst_id, tr.Is_System
      FROM hubtrade.documentstatus_transitions tr
      JOIN tmp_status_map    a ON a.src_id = tr.FromStatus_Id
      JOIN tmp_status_map_to b ON b.src_id = tr.ToStatus_Id
     WHERE tr.View_Type_Id = p_from_id;

    INSERT INTO tmp_status_result (type_id, created, deleted, kept)
    SELECT v_type, v_created, v_deleted,
           (SELECT GROUP_CONCAT(s.DocumentStatus_Name ORDER BY s.DocumentStatus_Order SEPARATOR ', ')
              FROM hubtrade.documentstatuses s
              LEFT JOIN tmp_status_map m ON m.dst_id = s.DocumentStatus_Id
             WHERE s.DocumentType_id = v_type AND m.dst_id IS NULL);

    SELECT MIN(t.DocumentType_Id) INTO v_type
      FROM hubtrade.documenttypes t
     WHERE FIND_IN_SET(t.DocumentType_Id, v_ids) > 0 AND t.DocumentType_Id > v_type;
  END WHILE;
  COMMIT;

  SELECT r.type_id AS DocumentType_Id, t.DocumentType_Name, r.created AS Created, r.deleted AS Deleted, r.kept AS Kept
    FROM tmp_status_result r
    JOIN hubtrade.documenttypes t ON t.DocumentType_Id = r.type_id
   ORDER BY t.Parents;
  DROP TEMPORARY TABLE IF EXISTS tmp_status_map, tmp_status_map_to, tmp_status_result;
END