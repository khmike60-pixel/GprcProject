CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocStatus_Delete`(
  IN p_ids TEXT)
begin
-- ---------------------------------------------------------------------
-- Удаление дополнительных статусов по списку Id.
--   p_ids — Id через запятую: '67,68'.
--   * Базовый статус (Is_Base = 1) не удаляется.
--   * Переходы и названия в представлениях удаляются вместе со статусом
--     (CASCADE).
--   * Статус, который стоит у документов или есть в их истории, не
--     удаляется (его пропускает DELETE IGNORE, внешние ключи).
--   * Статусы проверенного или утверждённого типа не удаляются
--     (DocType__Changed).
--   * Id, которых нет в базе, считаются удалёнными.
-- Результат: DocumentStatus_Id неудалённых статусов.
-- Используется: DocumentStatusRepository.DeleteIdsAsync
-- ---------------------------------------------------------------------
  DECLARE v_ids  TEXT DEFAULT REPLACE(IFNULL(p_ids, ''), ' ', '');
  DECLARE v_type INT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  IF v_ids <> '' AND v_ids NOT REGEXP '^[0-9]+(,[0-9]+)*$' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неверный список Id статусов';
  END IF;

  IF v_ids <> '' THEN
    START TRANSACTION;
    SELECT MIN(s.DocumentType_id) INTO v_type
      FROM hubtrade.documentstatuses s
     WHERE s.Is_Base = 0 AND FIND_IN_SET(s.DocumentStatus_Id, v_ids) > 0;
    WHILE v_type IS NOT NULL DO
      CALL hubtrade.DocType__Changed(v_type);
      SELECT MIN(s.DocumentType_id) INTO v_type
        FROM hubtrade.documentstatuses s
       WHERE s.Is_Base = 0 AND FIND_IN_SET(s.DocumentStatus_Id, v_ids) > 0 AND s.DocumentType_id > v_type;
    END WHILE;

    DELETE IGNORE FROM hubtrade.documentstatuses
     WHERE Is_Base = 0
       AND DocumentStatus_Id IN (
             SELECT j.id FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j);
    COMMIT;
  END IF;

  SELECT s.DocumentStatus_Id
    FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = j.id;
END