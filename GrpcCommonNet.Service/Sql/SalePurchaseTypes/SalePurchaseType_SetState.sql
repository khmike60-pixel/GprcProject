CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`SalePurchaseType_SetState`(
  IN  p_id          INT,
  IN  p_checked     TINYINT,        -- 1 — проверить, 0 — снять проверку, NULL — не менять
  IN  p_confirmed   TINYINT,        -- 1 — утвердить, 0 — снять утверждение, NULL — не менять
  IN  p_user_id     INT)            -- кто проверяет или утверждает
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Проверка и утверждение типа продажи/покупки (право на кнопки проверяет
-- клиент).
--   * Проверка и утверждение независимы: утвердить можно и без проверки.
--   * Если отметка уже стоит, её автор и дата не меняются.
--   * Проверенный или утверждённый тип и список его валют закрыты для
--     изменений (SalePurchaseType__Changed). Курсы типа — отдельные
--     записи со своими отметками: их вводят как обычно.
-- Используется: SalePurchaseTypeRepository.UpdateSalePurchaseTypeAsync
-- ---------------------------------------------------------------------
  DECLARE v_found INT DEFAULT 0;

  SELECT COUNT(*) INTO v_found FROM global_db.rfr_country_currency t WHERE t.id = p_id;
  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Тип продажи/покупки не найден';
  END IF;
  IF IFNULL(p_user_id, 0) <= 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не определён пользователь';
  END IF;

  IF p_checked IS NOT NULL THEN
    UPDATE global_db.rfr_country_currency t
       SET t.checked    = IF(p_checked <> 0, 1, 0),
           t.check_id   = IF(p_checked <> 0, p_user_id, NULL),
           t.check_date = IF(p_checked <> 0, NOW(), NULL)
     WHERE t.id = p_id
       AND (IFNULL(t.checked, 0) <> 0) <> (p_checked <> 0);
  END IF;

  IF p_confirmed IS NOT NULL THEN
    UPDATE global_db.rfr_country_currency t
       SET t.confirmed = IF(p_confirmed <> 0, 1, 0),
           t.conf_id   = IF(p_confirmed <> 0, p_user_id, NULL),
           t.conf_date = IF(p_confirmed <> 0, NOW(), NULL)
     WHERE t.id = p_id
       AND (IFNULL(t.confirmed, 0) <> 0) <> (p_confirmed <> 0);
  END IF;
END