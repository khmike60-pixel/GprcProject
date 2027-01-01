CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocType_SetState`(
  IN p_ids      TEXT,          -- Id типов через запятую: '4,10'
  IN p_checked  TINYINT,       -- 1 — проверить, 0 — снять проверку, NULL — не менять
  IN p_approved TINYINT,       -- 1 — утвердить, 0 — снять утверждение, NULL — не менять
  IN p_user_id  INT,           -- кто проверяет или утверждает
  IN p_user_by  VARCHAR(50))   -- его аббревиатура
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Проверка и утверждение типов документов (кнопки «Проверить» и
-- «Утвердить»; право на них проверяет клиент).
--   * Проверка и утверждение независимы: утвердить можно и без проверки.
--   * Если отметка уже стоит, её автор и дата не меняются.
--   * Проверенный или утверждённый тип, его статусы и переходы закрыты для изменений
--     (DocType__Changed), сам тип не удаляется (DocType_Delete).
-- Результат: типы из списка (t.*, ParentName).
-- Используется: DocumentTypeRepository.SetStateAsync
-- ---------------------------------------------------------------------
  DECLARE v_ids TEXT DEFAULT REPLACE(IFNULL(p_ids, ''), ' ', '');
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  IF v_ids NOT REGEXP '^[0-9]+(,[0-9]+)*$' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неверный список Id типов документов';
  END IF;
  IF IFNULL(p_user_id, 0) <= 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не определён пользователь';
  END IF;

  START TRANSACTION;
  IF p_checked IS NOT NULL THEN
    UPDATE hubtrade.documenttypes t
       SET t.Checked_UserId = IF(p_checked <> 0, p_user_id, NULL),
           t.Checked_By     = IF(p_checked <> 0, p_user_by, NULL),
           t.Checked_Date   = IF(p_checked <> 0, NOW(), NULL)
     WHERE FIND_IN_SET(t.DocumentType_Id, v_ids) > 0
       AND (t.Checked_Date IS NOT NULL) <> (p_checked <> 0);
  END IF;

  IF p_approved IS NOT NULL THEN
    UPDATE hubtrade.documenttypes t
       SET t.Approved_UserId = IF(p_approved <> 0, p_user_id, NULL),
           t.Approved_By     = IF(p_approved <> 0, LEFT(p_user_by, 5), NULL),
           t.Approved_Date   = IF(p_approved <> 0, NOW(), NULL)
     WHERE FIND_IN_SET(t.DocumentType_Id, v_ids) > 0
       AND (t.Approved_Date IS NOT NULL) <> (p_approved <> 0);
  END IF;
  COMMIT;

  SELECT t.*, p.DocumentType_Name AS ParentName
    FROM hubtrade.documenttypes t
    LEFT JOIN hubtrade.documenttypes p ON p.DocumentType_Id = t.ParentId
   WHERE FIND_IN_SET(t.DocumentType_Id, v_ids) > 0
   ORDER BY t.Parents;
END