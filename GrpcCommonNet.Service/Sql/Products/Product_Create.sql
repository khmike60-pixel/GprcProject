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
END
