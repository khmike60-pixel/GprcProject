CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocType__Changed`(
  IN p_type_id INT)            -- тип или представление, который сейчас изменят
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: вызывается перед изменением типа документа, его статусов
-- или переходов.
--   * Проверенный или утверждённый тип не меняется — ошибка: сначала
--     снимают отметку (DocType_SetState).
-- Транзакцией не управляет.
-- Используется: DocType_Update, DocType_Move, DocStatus_Create,
--   DocStatus_Update, DocStatus_Delete, DocStatus_SetTransitions,
--   DocStatus_Transfer
-- ---------------------------------------------------------------------
  DECLARE v_msg VARCHAR(128) DEFAULT NULL;

  SELECT CONCAT('Тип «', LEFT(t.DocumentType_Name, 50), '» ',
                CASE WHEN t.Approved_Date IS NULL THEN 'проверен: сначала снимите проверку'
                     WHEN t.Checked_Date  IS NULL THEN 'утверждён: сначала снимите утверждение'
                     ELSE 'проверен и утверждён: сначала снимите обе отметки' END) INTO v_msg
    FROM hubtrade.documenttypes t
   WHERE t.DocumentType_Id = p_type_id AND (t.Approved_Date IS NOT NULL OR t.Checked_Date IS NOT NULL);
  IF v_msg IS NOT NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;
END