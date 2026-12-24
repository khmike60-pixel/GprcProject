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
END
