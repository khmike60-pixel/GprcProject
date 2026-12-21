-- 38. Временно: складские документы удаляются в любом статусе (для проверки).
--     WhDoc_Delete больше не смотрит на статус. Вместе с документом удаляются
--     документы, которые система создала по нему (приём с другого склада, Basis_Id).
--     После этого скрипта владелец триггеров запускает 38t_Wh_triggers.sql:
--     до этого триггер даст удалить только черновик или отменённый документ.
--     Вернуть ограничение: скрипт 37 (WhDoc_Delete) и 37t (триггер).
--     Данные не меняются.

DROP PROCEDURE IF EXISTS cwatis.WhDoc_Delete;

DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDoc_Delete`(
  IN p_ids TEXT)
begin
-- ---------------------------------------------------------------------
-- Удаление складских документов по списку Id одним запросом.
--   p_ids — Id через запятую: '12,15,20'.
--   * ВРЕМЕННО (скрипт 38): документы удаляются в любом статусе.
--   * Вместе с документом удаляются документы, которые система создала по нему
--     (у типа нет ручного перехода из DRAFT; ссылка Basis_Id) — приём с другого склада.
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
    -- Документы, созданные системой по удаляемым документам
    DELETE IGNORE c
      FROM cwatis.wh_documents c
     WHERE c.Basis_Id IN (
             SELECT j.id
               FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j)
       AND NOT EXISTS (SELECT 1 FROM cwatis.documenttype_transitions x
                        WHERE x.DocumentType_Id = c.DocumentType_Id
                          AND x.From_Code = 'DRAFT' AND x.Is_System = 0);

    DELETE IGNORE FROM cwatis.wh_documents
     WHERE WhDocument_Id IN (
             SELECT j.id
               FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j)
     ORDER BY WhDocument_Id DESC;
  END IF;

  SELECT d.WhDocument_Id
    FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
    JOIN cwatis.wh_documents d ON d.WhDocument_Id = j.id;
END$$
DELIMITER ;
