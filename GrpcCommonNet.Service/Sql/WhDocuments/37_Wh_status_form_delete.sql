-- 37. Складские документы: статусы для формы статусов и удаление отменённых.
--     1. WhDoc_GetStatus — четвёртый результат: статусы представления
--        (для формы статусов со строками статусов).
--     2. WhDoc_Delete — удаляет и отменённые документы (по таблице статусов:
--        CANCELLED «может быть удален» у заявок и отгрузки на другой склад).
--     После этого скрипта владелец триггеров запускает 37t_Wh_triggers.sql:
--     до этого триггер не даст удалить отменённый документ.
--     Данные не меняются.

DROP PROCEDURE IF EXISTS cwatis.WhDoc_GetStatus;

DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDoc_GetStatus`(
  IN p_id      INT,
  IN p_view_id INT)
begin
-- ---------------------------------------------------------------------
-- Статус складского документа для формы статусов, в представлении
-- p_view_id (0/NULL — тип документа). Четыре результата:
--   1. Документ: текущий статус (код, наименование в представлении,
--      краткое, дата).
--   2. История: переходы по порядку (наименования — в представлении).
--   3. Переходы пользователя из текущего статуса в этом представлении
--      (системные не показываются).
--   4. Статусы представления для формы: те, что есть в его переходах
--      (ручных и системных), и текущий статус документа; по порядку.
-- Используется: WhDocumentRepository.GetStatusAsync
-- ---------------------------------------------------------------------
  DECLARE v_type_id INT;
  DECLARE v_view_id INT;
  DECLARE v_code    VARCHAR(30);

  SELECT d.DocumentType_Id, d.Status_Code INTO v_type_id, v_code
    FROM cwatis.wh_documents d WHERE d.WhDocument_Id = p_id;
  IF v_type_id IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;
  SET v_view_id = IFNULL(NULLIF(p_view_id, 0), v_type_id);

  SELECT d.WhDocument_Id, v_view_id AS View_Type_Id, d.Status_Code, d.Status_Date,
         IFNULL(n.Status_Name, b.DocumentStatus_Name) AS Status_Name, b.DocumentStatus_Short AS Status_Short
    FROM cwatis.wh_documents d
    JOIN cwatis.documentstatus_base b ON b.DocumentStatus_Code = d.Status_Code
    LEFT JOIN cwatis.documenttype_status_names n ON n.DocumentType_Id = v_view_id AND n.Status_Code = d.Status_Code
   WHERE d.WhDocument_Id = p_id;

  SELECT h.History_Id, h.From_Code, IFNULL(nf.Status_Name, bf.DocumentStatus_Name) AS From_Name,
         h.To_Code, IFNULL(nt.Status_Name, bt.DocumentStatus_Name) AS To_Name,
         h.Status_Date, h.Reason, h.Is_System, h.create_at, h.create_by, h.create_userid
    FROM cwatis.whdocument_status_history h
    LEFT JOIN cwatis.documentstatus_base bf ON bf.DocumentStatus_Code = h.From_Code
    LEFT JOIN cwatis.documenttype_status_names nf ON nf.DocumentType_Id = v_view_id AND nf.Status_Code = h.From_Code
    JOIN cwatis.documentstatus_base bt ON bt.DocumentStatus_Code = h.To_Code
    LEFT JOIN cwatis.documenttype_status_names nt ON nt.DocumentType_Id = v_view_id AND nt.Status_Code = h.To_Code
   WHERE h.WhDocument_Id = p_id
   ORDER BY h.History_Id;

  SELECT x.To_Code, IFNULL(n.Status_Name, b.DocumentStatus_Name) AS To_Name, b.DocumentStatus_Order
    FROM cwatis.documenttype_transitions x
    JOIN cwatis.documentstatus_base b ON b.DocumentStatus_Code = x.To_Code
    LEFT JOIN cwatis.documenttype_status_names n ON n.DocumentType_Id = v_view_id AND n.Status_Code = x.To_Code
   WHERE x.DocumentType_Id = v_view_id
     AND x.From_Code = v_code
     AND x.Is_System = 0
   ORDER BY b.DocumentStatus_Order;

  SELECT b.DocumentStatus_Code AS Status_Code,
         IFNULL(n.Status_Name, b.DocumentStatus_Name) AS Status_Name,
         b.DocumentStatus_Short AS Status_Short, b.DocumentStatus_Order
    FROM cwatis.documentstatus_base b
    LEFT JOIN cwatis.documenttype_status_names n ON n.DocumentType_Id = v_view_id AND n.Status_Code = b.DocumentStatus_Code
   WHERE b.DocumentStatus_Code = v_code
      OR EXISTS (SELECT 1 FROM cwatis.documenttype_transitions x
                  WHERE x.DocumentType_Id = v_view_id
                    AND (x.From_Code = b.DocumentStatus_Code OR x.To_Code = b.DocumentStatus_Code))
   ORDER BY b.DocumentStatus_Order;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS cwatis.WhDoc_Delete;

DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDoc_Delete`(
  IN p_ids TEXT)
begin
-- ---------------------------------------------------------------------
-- Удаление складских документов по списку Id одним запросом.
--   p_ids — Id через запятую: '12,15,20'.
--   * Удаляются документы в статусе DRAFT и документы в статусе CANCELLED,
--     которые создаёт пользователь (у типа есть ручной переход из DRAFT).
--     Документы, которые создаёт система (приём с другого склада), в статусе
--     CANCELLED отдельно не удаляются.
--   * Вместе с отменённой отгрузкой на другой склад удаляется созданный по ней
--     и отменённый системой приём с другого склада (Basis_Id).
--   * Документ, на который ссылается другой документ (заявка, основание),
--     не удаляется: его пропускает DELETE IGNORE (внешний ключ).
--     ORDER BY Id DESC: ссылающийся документ удаляется раньше основания.
--   * Строки и история статусов удаляются каскадом.
--   * Id, которых нет в базе, считаются удалёнными.
-- Результат: WhDocument_Id неудалённых документов.
-- Используется: WhDocumentRepository.DeleteIdsAsync
-- ---------------------------------------------------------------------
  DECLARE v_ids TEXT DEFAULT REPLACE(IFNULL(p_ids, ''), ' ', '');

  IF v_ids <> '' AND v_ids NOT REGEXP '^[0-9]+(,[0-9]+)*$' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неверный список Id документов';
  END IF;

  IF v_ids <> '' THEN
    -- Отменённые документы, созданные системой по удаляемым отменённым документам
    DELETE IGNORE c
      FROM cwatis.wh_documents c
      JOIN cwatis.wh_documents p ON p.WhDocument_Id = c.Basis_Id
     WHERE p.WhDocument_Id IN (
             SELECT j.id
               FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j)
       AND p.Status_Code = 'CANCELLED'
       AND c.Status_Code = 'CANCELLED'
       AND NOT EXISTS (SELECT 1 FROM cwatis.documenttype_transitions x
                        WHERE x.DocumentType_Id = c.DocumentType_Id
                          AND x.From_Code = 'DRAFT' AND x.Is_System = 0);

    DELETE IGNORE FROM cwatis.wh_documents
     WHERE WhDocument_Id IN (
             SELECT j.id
               FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j)
       AND (Status_Code = 'DRAFT'
            OR (Status_Code = 'CANCELLED'
                AND EXISTS (SELECT 1 FROM cwatis.documenttype_transitions x
                             WHERE x.DocumentType_Id = wh_documents.DocumentType_Id
                               AND x.From_Code = 'DRAFT' AND x.Is_System = 0)))
     ORDER BY WhDocument_Id DESC;
  END IF;

  SELECT d.WhDocument_Id
    FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
    JOIN cwatis.wh_documents d ON d.WhDocument_Id = j.id;
END$$
DELIMITER ;
