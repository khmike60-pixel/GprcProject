CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocType_Delete`(IN p_ids TEXT)
begin
-- ---------------------------------------------------------------------
-- Удаление типов документов по списку Id одним запросом.
--   p_ids — Id через запятую: '120,121'.
--   * Удаляется только лист: тип с подчинёнными типами пропускает
--     DELETE IGNORE (внешний ключ fk_contracttypes_parent).
--     Подчинённые удаляются раньше родителя (по глубине в дереве),
--     поэтому родитель и его потомки из одного списка удаляются за раз.
--   * Статусы типа удаляются вместе с ним (CASCADE). Тип, на который
--     или на чьи статусы ссылаются документы, не удаляется (внешние ключи).
--   * Id, которых нет в базе, считаются удалёнными.
--   * Проверенный или утверждённый тип не удаляется.
-- Результат: DocumentType_Id и Reason (причина, если известна) неудалённых типов.
-- Используется: DocumentTypeRepository.DeleteIdsAsync, DeleteByIdAsync
-- ---------------------------------------------------------------------
  DECLARE v_ids TEXT DEFAULT REPLACE(IFNULL(p_ids, ''), ' ', '');

  IF v_ids <> '' AND v_ids NOT REGEXP '^[0-9]+(,[0-9]+)*$' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неверный список Id типов документов';
  END IF;

  IF v_ids <> '' THEN
    -- глубина каждого типа из списка: число его предков
    DROP TEMPORARY TABLE IF EXISTS tmp_doctype_del;
    CREATE TEMPORARY TABLE tmp_doctype_del (id INT PRIMARY KEY, lvl INT NOT NULL);
    INSERT INTO tmp_doctype_del (id, lvl)
    WITH RECURSIVE up AS (
      SELECT d.DocumentType_Id AS id, d.ParentId AS parent_id, 0 AS lvl
        FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
        JOIN hubtrade.documenttypes d ON d.DocumentType_Id = j.id
      UNION ALL
      SELECT up.id, d.ParentId, up.lvl + 1
        FROM up
        JOIN hubtrade.documenttypes d ON d.DocumentType_Id = up.parent_id
    )
    SELECT id, MAX(lvl) FROM up GROUP BY id;

    DELETE IGNORE FROM hubtrade.documenttypes
     WHERE Approved_Date IS NULL AND Checked_Date IS NULL
       AND DocumentType_Id IN (
             SELECT j.id
               FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j)
     ORDER BY (SELECT t.lvl FROM tmp_doctype_del t WHERE t.id = DocumentType_Id) DESC;

    DROP TEMPORARY TABLE IF EXISTS tmp_doctype_del;
  END IF;

  SELECT d.DocumentType_Id,
         CASE WHEN d.Approved_Date IS NOT NULL THEN 'тип утверждён'
              WHEN d.Checked_Date  IS NOT NULL THEN 'тип проверен' ELSE '' END AS Reason
    FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
    JOIN hubtrade.documenttypes d ON d.DocumentType_Id = j.id;
END
