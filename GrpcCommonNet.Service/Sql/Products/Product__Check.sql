CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Product__Check`(
  IN p_id            INT,            -- изменяемый товар; NULL — новый
  IN p_parent_id     INT,            -- вид товара (родитель)
  IN p_mcode         VARCHAR(200),   -- краткое наименование
  IN p_name          VARCHAR(4000),  -- полное наименование
  IN p_type          INT,            -- 0 товар, 1 услуга, 2 наша продукция
  IN p_unit_id       INT,
  IN p_producer_id   INT,
  IN p_trademark_id  INT,
  IN p_our_code      VARCHAR(250))
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: проверка товара перед созданием и изменением.
--   * Родитель — вид товара (IsGoodKind = 1).
--   * Краткое и полное наименования, единица измерения обязательны.
--   * Тип: 0 — товар, 1 — услуга, 2 — наша продукция.
--   * Производитель — субъект m_subject; торговая марка — good_trademarks.
--     Если у марки есть владелец, он должен совпадать с производителем.
--   * Наш артикул (если указан) уникален среди всех записей каталога.
--   Краткое наименование на уникальность не проверяется.
-- Используется: Product_Create, Product_Update
-- ---------------------------------------------------------------------
  DECLARE v_msg   VARCHAR(500);
  DECLARE v_owner INT DEFAULT NULL;
  DECLARE v_found INT DEFAULT 0;

  SELECT 1 INTO v_found
    FROM global_db.rfr_goods_tree k
   WHERE k.MGoodGroupId = p_parent_id
     AND k.IsGoodKind = 1;
  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Товар можно добавить только в вид товара каталога';
  END IF;

  IF TRIM(IFNULL(p_mcode, '')) = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указано краткое наименование товара';
  END IF;
  IF TRIM(IFNULL(p_name, '')) = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указано полное наименование товара';
  END IF;
  IF p_type IS NULL OR p_type NOT IN (0, 1, 2) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неизвестный тип товара';
  END IF;

  SET v_found = 0;
  SELECT 1 INTO v_found FROM global_db.rfr_units u WHERE u.UnitId = p_unit_id;
  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указана единица измерения товара';
  END IF;

  IF p_producer_id IS NOT NULL THEN
    SET v_found = 0;
    SELECT 1 INTO v_found FROM global_db.m_subject s WHERE s.ID_M_SUBJ = p_producer_id;
    IF v_found = 0 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Производитель не найден';
    END IF;
  END IF;

  IF p_trademark_id IS NOT NULL THEN
    SET v_found = 0;
    SELECT 1, t.ProducerId INTO v_found, v_owner FROM global_db.good_trademarks t WHERE t.Id = p_trademark_id;
    IF v_found = 0 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Торговая марка не найдена';
    END IF;
    IF v_owner IS NOT NULL AND p_producer_id IS NOT NULL AND v_owner <> p_producer_id THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Торговая марка принадлежит другому производителю';
    END IF;
  END IF;

  IF TRIM(IFNULL(p_our_code, '')) <> '' THEN
    SELECT CONCAT('Наш артикул «', TRIM(p_our_code), '» уже есть у товара «', g.MCode, '»') INTO v_msg
      FROM global_db.rfr_goods_tree g
     WHERE g.OurGoodCode = TRIM(p_our_code)
       AND g.MGoodGroupId <> IFNULL(p_id, 0)
     LIMIT 1;
    IF v_msg IS NOT NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;
  END IF;
END
