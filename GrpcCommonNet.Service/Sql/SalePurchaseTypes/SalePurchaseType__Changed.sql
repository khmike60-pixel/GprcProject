CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`SalePurchaseType__Changed`(
  IN  p_id          INT)            -- тип, который сейчас изменят
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: вызывается перед изменением типа продажи/покупки и списка
-- его используемых валют.
--   * Проверенный или утверждённый тип не меняется — ошибка: сначала
--     снимают отметку (SalePurchaseType_SetState).
-- Используется: SalePurchaseType_Update, SalePurchaseType_SetCurrencies
-- ---------------------------------------------------------------------
  DECLARE v_msg VARCHAR(128) DEFAULT NULL;

  SELECT CONCAT('Тип «', LEFT(t.comment, 50), '» ',
                CASE WHEN IFNULL(t.confirmed, 0) = 0 THEN 'проверен: сначала снимите проверку'
                     WHEN IFNULL(t.checked, 0) = 0   THEN 'утверждён: сначала снимите утверждение'
                     ELSE 'проверен и утверждён: сначала снимите обе отметки' END) INTO v_msg
    FROM global_db.rfr_country_currency t
   WHERE t.id = p_id AND (IFNULL(t.confirmed, 0) <> 0 OR IFNULL(t.checked, 0) <> 0);
  IF v_msg IS NOT NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;
END