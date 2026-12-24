-- 48. Товары каталога: создание и изменение (форма «Товар»).
--     * global_db.Product_Create, Product_Update (по маске полей),
--       служебные Product__Check, Product__SetPath.
--     * Тип: 0 — товар (IsWork 0, IsService 0), 1 — услуга (IsService 1),
--       2 — наша продукция (IsWork 2).
--     * Товар создаётся только в виде товара (IsGoodKind = 1); наш артикул,
--       если указан, уникален; торговая марка — того же производителя.
--     Таблица не меняется. Триггеры не меняются.

DROP PROCEDURE IF EXISTS global_db.Product__Check;
DELIMITER $$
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
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS global_db.Product__SetPath;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Product__SetPath`(
  IN p_id INT)
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: пути товара по родителю (как SetParentsIds_goods_tree):
--   ParentIds    — Id от корня через запятую, включая сам товар;
--   ParentMCodes — краткие наименования от корня через '   /   ',
--                  с завершающим '   /  '.
-- Товар — лист каталога: у него нет вложенных записей.
-- Используется: Product_Create, Product_Update
-- ---------------------------------------------------------------------
  UPDATE global_db.rfr_goods_tree g
    JOIN global_db.rfr_goods_tree p ON p.MGoodGroupId = g.ParentId
     SET g.ParentIds    = CONCAT(IFNULL(NULLIF(p.ParentIds, ''), p.MGoodGroupId), ',', g.MGoodGroupId),
         g.ParentMCodes = CONCAT(IFNULL(p.ParentMCodes, ''), IF(IFNULL(p.ParentMCodes, '') = '', '', ' '), g.MCode, '   /  ')
   WHERE g.MGoodGroupId = p_id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS global_db.Product_Create;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Product_Create`(
  IN  p_parent_id     INT,            -- вид товара каталога
  IN  p_mcode         VARCHAR(200),   -- краткое наименование (MCode)
  IN  p_name          VARCHAR(4000),  -- полное наименование (Name)
  IN  p_type          INT,            -- 0 товар, 1 услуга, 2 наша продукция
  IN  p_unit_id       INT,            -- единица измерения
  IN  p_producer_id   INT,            -- производитель (m_subject); NULL/0 — нет
  IN  p_trademark_id  INT,            -- торговая марка (good_trademarks); NULL/0 — нет
  IN  p_producer_code VARCHAR(250),   -- артикул производителя
  IN  p_our_code      VARCHAR(250),   -- наш артикул (УУТИ)
  OUT p_id            INT)
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Создание товара (услуги, нашей продукции) в виде товара каталога.
--   * Проверки — Product__Check.
--   * Тип: товар — IsWork 0, IsService 0; услуга — IsService 1;
--     наша продукция — IsWork 2.
--   * Пути ParentIds / ParentMCodes — Product__SetPath.
-- Результат: p_id — Id нового товара.
-- Используется: ProductRepository.CreateAsync
-- ---------------------------------------------------------------------
  DECLARE v_producer  INT DEFAULT NULLIF(p_producer_id, 0);
  DECLARE v_trademark INT DEFAULT NULLIF(p_trademark_id, 0);

  CALL global_db.Product__Check(NULL, p_parent_id, p_mcode, p_name, p_type, p_unit_id,
                                v_producer, v_trademark, p_our_code);

  INSERT INTO global_db.rfr_goods_tree
         (ParentId, MCode, Name, IsGood, IsGoodKind, IsWork, IsService, UnitId,
          ProducerId, GoodTrademarkId, ProducerGoodCode, OurGoodCode)
  VALUES (p_parent_id, TRIM(p_mcode), TRIM(p_name), 1, 0, IF(p_type = 2, 2, 0), IF(p_type = 1, 1, 0), p_unit_id,
          v_producer, v_trademark, NULLIF(TRIM(p_producer_code), ''), NULLIF(TRIM(p_our_code), ''));

  SET p_id = LAST_INSERT_ID();
  CALL global_db.Product__SetPath(p_id);
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS global_db.Product_Update;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Product_Update`(
  IN p_id            INT,
  IN p_mask          TEXT,           -- изменяемые поля через запятую (имена как в proto Product):
                                     -- name, name_our, type, unit_id, vendor, trademark_id,
                                     -- producer_code, our_code
  IN p_mcode         VARCHAR(200),
  IN p_name          VARCHAR(4000),
  IN p_type          INT,
  IN p_unit_id       INT,
  IN p_producer_id   INT,
  IN p_trademark_id  INT,
  IN p_producer_code VARCHAR(250),
  IN p_our_code      VARCHAR(250))
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Изменение товара по маске полей. Родитель (вид товара) не меняется.
--   * Проверки — Product__Check по итоговым значениям.
--   * При смене краткого наименования пересчитывается ParentMCodes.
-- Используется: ProductRepository.UpdateAsync
-- ---------------------------------------------------------------------
  DECLARE v_mask      TEXT DEFAULT REPLACE(IFNULL(p_mask, ''), ' ', '');
  DECLARE v_found     INT DEFAULT 0;
  DECLARE v_parent    INT;
  DECLARE v_mcode     VARCHAR(200);
  DECLARE v_name      VARCHAR(4000);
  DECLARE v_type      INT;
  DECLARE v_unit      INT;
  DECLARE v_producer  INT;
  DECLARE v_trademark INT;
  DECLARE v_pcode     VARCHAR(250);
  DECLARE v_our       VARCHAR(250);

  SELECT 1, g.ParentId, g.MCode, g.Name,
         CASE WHEN g.IsService = 1 THEN 1 WHEN g.IsWork = 2 THEN 2 ELSE 0 END,
         g.UnitId, g.ProducerId, g.GoodTrademarkId, g.ProducerGoodCode, g.OurGoodCode
    INTO v_found, v_parent, v_mcode, v_name, v_type, v_unit, v_producer, v_trademark, v_pcode, v_our
    FROM global_db.rfr_goods_tree g
   WHERE g.MGoodGroupId = p_id
     AND g.IsGood = 1
     FOR UPDATE;

  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Товар не найден';
  END IF;

  IF FIND_IN_SET('name', v_mask)          THEN SET v_mcode = p_mcode; END IF;
  IF FIND_IN_SET('name_our', v_mask)      THEN SET v_name = p_name; END IF;
  IF FIND_IN_SET('type', v_mask)          THEN SET v_type = p_type; END IF;
  IF FIND_IN_SET('unit_id', v_mask)       THEN SET v_unit = p_unit_id; END IF;
  IF FIND_IN_SET('vendor', v_mask)        THEN SET v_producer = NULLIF(p_producer_id, 0); END IF;
  IF FIND_IN_SET('trademark_id', v_mask)  THEN SET v_trademark = NULLIF(p_trademark_id, 0); END IF;
  IF FIND_IN_SET('producer_code', v_mask) THEN SET v_pcode = NULLIF(TRIM(p_producer_code), ''); END IF;
  IF FIND_IN_SET('our_code', v_mask)      THEN SET v_our = NULLIF(TRIM(p_our_code), ''); END IF;

  CALL global_db.Product__Check(p_id, v_parent, v_mcode, v_name, v_type, v_unit,
                                v_producer, v_trademark, v_our);

  UPDATE global_db.rfr_goods_tree g
     SET g.MCode            = TRIM(v_mcode),
         g.Name             = TRIM(v_name),
         g.IsWork           = IF(v_type = 2, 2, 0),
         g.IsService        = IF(v_type = 1, 1, 0),
         g.UnitId           = v_unit,
         g.ProducerId       = v_producer,
         g.GoodTrademarkId  = v_trademark,
         g.ProducerGoodCode = v_pcode,
         g.OurGoodCode      = v_our
   WHERE g.MGoodGroupId = p_id;

  IF FIND_IN_SET('name', v_mask) THEN
    CALL global_db.Product__SetPath(p_id);
  END IF;
END$$
DELIMITER ;
