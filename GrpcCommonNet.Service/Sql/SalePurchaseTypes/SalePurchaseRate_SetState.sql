CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`SalePurchaseRate_SetState`(
  IN p_id        INT,
  IN p_checked   TINYINT,           -- 1 — проверить, 0 — снять проверку, NULL — не менять
  IN p_confirmed TINYINT,           -- 1 — утвердить, 0 — снять утверждение, NULL — не менять
  IN p_user_id   INT)               -- кто проверяет или утверждает
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Проверка и утверждение курсов типа продажи/покупки.
--   * Проверка и утверждение независимы: утвердить можно и без проверки.
--   * Если отметка уже стоит, её автор и дата не меняются.
--   * Проверенные или утверждённые курсы закрыты для правки и удаления
--     (SalePurchaseRate_Update, SalePurchaseRate_Delete).
-- Используется: SalePurchaseTypeRepository.UpdateSalePurchaseRateAsync
-- ---------------------------------------------------------------------
  DECLARE v_found INT DEFAULT 0;

  SELECT COUNT(*) INTO v_found FROM global_db.rfr_price_params r WHERE r.priceparams_id = p_id;
  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Курсы не найдены';
  END IF;
  IF IFNULL(p_user_id, 0) <= 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не определён пользователь';
  END IF;

  IF p_checked IS NOT NULL THEN
    UPDATE global_db.rfr_price_params r
       SET r.priceparams_checked    = IF(p_checked <> 0, 1, 0),
           r.priceparams_checker_id = IF(p_checked <> 0, p_user_id, NULL),
           r.priceparams_check_date = IF(p_checked <> 0, NOW(), NULL)
     WHERE r.priceparams_id = p_id
       AND (IFNULL(r.priceparams_checked, 0) <> 0) <> (p_checked <> 0);
  END IF;

  IF p_confirmed IS NOT NULL THEN
    UPDATE global_db.rfr_price_params r
       SET r.priceparams_confirmed    = IF(p_confirmed <> 0, 1, 0),
           r.priceparams_confirmer_id = IF(p_confirmed <> 0, p_user_id, NULL),
           r.priceparams_conf_date    = IF(p_confirmed <> 0, NOW(), NULL)
     WHERE r.priceparams_id = p_id
       AND (IFNULL(r.priceparams_confirmed, 0) <> 0) <> (p_confirmed <> 0);
  END IF;
END