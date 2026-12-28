-- =====================================================================
-- 53. Удаление складских документов: только DRAFT и CANCELLED
-- ---------------------------------------------------------------------
-- Возвращает ограничение, временно снятое скриптом 38 (и повторённое в 52).
-- Выполнять, когда удаление документов в любом статусе больше не нужно.
-- Триггеры не меняются. После выполнения перенести процедуру в
-- Sql/WhDocuments/WhDoc_Delete.sql.
-- =====================================================================
SET NAMES utf8mb4;
SET @old_mode = @@SESSION.sql_mode;
SET SESSION sql_mode = 'STRICT_TRANS_TABLES';

DROP PROCEDURE IF EXISTS hubtrade.WhDoc_Delete;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDoc_Delete`(
  IN p_ids TEXT)
begin
-- ---------------------------------------------------------------------
-- Удаление складских документов по списку Id.
--   p_ids — Id через запятую: '12,15,20'.
--   * Удаляются только документы в статусе категории DRAFT или CANCELLED;
--     остальные возвращаются как неудалённые.
--   * Удаляются только документы вида WH (контракт этим списком не удалить).
--   * Вместе с документом удаляются документы, которые система создала по
--     нему (у типа нет ручного перехода из DRAFT; Basis_Id) — приём с
--     другого склада.
--   * Документ, на который ссылается другой документ (заявка, основание,
--     контракт), не удаляется: его пропускает DELETE IGNORE (внешний ключ).
--     Ссылающийся документ удаляется раньше (по убыванию Id).
--   * Строки, ордера и история удаляются каскадом.
--   * Id, которых нет в базе, считаются удалёнными.
-- Результат: WhDocument_Id неудалённых документов.
-- Используется: WhDocumentRepository.DeleteIdsAsync
-- ---------------------------------------------------------------------
  DECLARE v_ids TEXT DEFAULT REPLACE(IFNULL(p_ids, ''), ' ', '');

  IF v_ids <> '' AND v_ids NOT REGEXP '^[0-9]+(,[0-9]+)*$' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неверный список Id документов';
  END IF;

  IF v_ids <> '' THEN
    DROP TEMPORARY TABLE IF EXISTS tmp_whdoc_del;
    CREATE TEMPORARY TABLE tmp_whdoc_del (Doc_Id INT NOT NULL PRIMARY KEY);

    INSERT IGNORE INTO tmp_whdoc_del (Doc_Id)
    SELECT r.Doc_Id
      FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
      JOIN hubtrade.doc_registry r ON r.Doc_Id = j.id
      JOIN hubtrade.wh_documents d ON d.WhDocument_Id = r.Doc_Id
      JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
     WHERE s.DocumentStatus_Code IN ('DRAFT', 'CANCELLED');

    -- документы, созданные системой по удаляемым документам
    INSERT IGNORE INTO tmp_whdoc_del (Doc_Id)
    SELECT c.Doc_Id
      FROM hubtrade.doc_registry c
      JOIN hubtrade.wh_documents d ON d.WhDocument_Id = c.Doc_Id
     WHERE c.Basis_Id IN (SELECT r.Doc_Id
                            FROM hubtrade.doc_registry r
                            JOIN hubtrade.documentstatuses s1 ON s1.DocumentStatus_Id = r.DocumentStatus_Id
                           WHERE FIND_IN_SET(r.Doc_Id, v_ids)
                             AND s1.DocumentStatus_Code IN ('DRAFT', 'CANCELLED'))
       AND NOT EXISTS (SELECT 1 FROM hubtrade.documentstatus_transitions x
                         JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = x.FromStatus_Id
                        WHERE x.View_Type_Id = c.DocumentType_Id
                          AND s.DocumentStatus_Code = 'DRAFT' AND x.Is_System = 0);

    -- заявка, на которую ссылается документ не из списка (wh_documents.Request_Id),
    -- не удаляется
    DROP TEMPORARY TABLE IF EXISTS tmp_whdoc_del2;
    CREATE TEMPORARY TABLE tmp_whdoc_del2 (Doc_Id INT NOT NULL PRIMARY KEY);
    INSERT INTO tmp_whdoc_del2 (Doc_Id) SELECT Doc_Id FROM tmp_whdoc_del;
    DELETE t FROM tmp_whdoc_del t
      JOIN hubtrade.wh_documents q ON q.Request_Id = t.Doc_Id
      LEFT JOIN tmp_whdoc_del2 k ON k.Doc_Id = q.WhDocument_Id
     WHERE k.Doc_Id IS NULL;

    DELETE IGNORE FROM hubtrade.doc_registry
     WHERE Doc_Id IN (SELECT t.Doc_Id FROM tmp_whdoc_del t)
     ORDER BY Doc_Id DESC;

    DROP TEMPORARY TABLE IF EXISTS tmp_whdoc_del;
    DROP TEMPORARY TABLE IF EXISTS tmp_whdoc_del2;
  END IF;

  SELECT r.Doc_Id AS WhDocument_Id
    FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
    JOIN hubtrade.doc_registry r ON r.Doc_Id = j.id;
END$$
DELIMITER ;

SET SESSION sql_mode = @old_mode;
