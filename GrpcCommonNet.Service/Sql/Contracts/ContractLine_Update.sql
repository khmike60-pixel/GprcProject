CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`ContractLine_Update`(
  IN p_id            INT,
  IN p_mask          TEXT,
  IN p_order         INT,
  IN p_operation     VARCHAR(20),
  IN p_name          VARCHAR(255),
  IN p_good_id       INT,
  IN p_unit_id       INT,
  IN p_qty           DECIMAL(20,2),
  IN p_price         DECIMAL(20,2),
  IN p_is_vat        TINYINT,
  IN p_vat_prc       DECIMAL(5,2),
  IN p_comment       TEXT,
  IN p_round         DECIMAL(10,4),
  IN p_specification TINYINT,
  IN p_added_from    VARCHAR(10),
  IN p_supplier_id   TEXT,
  IN p_base_discount DECIMAL(5,2),
  IN p_discount_add  DECIMAL(5,2),
  IN p_base_price    DECIMAL(20,2),
  IN p_previous_id   INT,
  IN p_user_id       INT,
  IN p_user_by       VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Изменение строки контракта по маске.
--   p_mask — имена как в MappingLine: order, operation, name, product.id,
--     unit.id, qty, price, is_vat, vat_prc, comment, round_for_line,
--     specification, added_from, supplier.id, base_discount,
--     discount_additional, base_price, previous_id.
--   * Суммы строки считает триггер tr_contractlines_before_update
--     (amount, sum_vat, sum из маски не берутся).
--   * Итоги контракта в реестре — по строкам (Contract__RecalcSums).
--   * Своей транзакции нет.
-- Используется: ContractRepository.UpdateLineAsync
-- ---------------------------------------------------------------------
  DECLARE v_mask     TEXT DEFAULT REPLACE(LOWER(IFNULL(p_mask, '')), ' ', '');
  DECLARE v_contract INT;

  SELECT l.contract_id INTO v_contract FROM hubtrade.contractlines l WHERE l.contractline_id = p_id FOR UPDATE;
  IF v_contract IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Строка контракта не найдена';
  END IF;

  UPDATE hubtrade.contractlines l
     SET l.contractline_order        = IF(FIND_IN_SET('order', v_mask),               p_order,                      l.contractline_order),
         l.operation                 = IF(FIND_IN_SET('operation', v_mask),           IFNULL(p_operation, ''),      l.operation),
         l.contractline_Name         = IF(FIND_IN_SET('name', v_mask),                p_name,                       l.contractline_Name),
         l.rfr_MGoodGroupId          = IF(FIND_IN_SET('product.id', v_mask),          NULLIF(p_good_id, 0),         l.rfr_MGoodGroupId),
         l.UnitId                    = IF(FIND_IN_SET('unit.id', v_mask),             NULLIF(p_unit_id, 0),         l.UnitId),
         l.contractline_qty          = IF(FIND_IN_SET('qty', v_mask),                 p_qty,                        l.contractline_qty),
         l.contractline_price        = IF(FIND_IN_SET('price', v_mask),               p_price,                      l.contractline_price),
         l.IsVat                     = IF(FIND_IN_SET('is_vat', v_mask),              IFNULL(p_is_vat, 0),          l.IsVat),
         l.contractline_vat_prc      = IF(FIND_IN_SET('vat_prc', v_mask),             p_vat_prc,                    l.contractline_vat_prc),
         l.Comment                   = IF(FIND_IN_SET('comment', v_mask),             p_comment,                    l.Comment),
         l.RoundForLine              = IF(FIND_IN_SET('round_for_line', v_mask),      p_round,                      l.RoundForLine),
         l.Specification             = IF(FIND_IN_SET('specification', v_mask),       p_specification,              l.Specification),
         l.Added_From                = IF(FIND_IN_SET('added_from', v_mask),          p_added_from,                 l.Added_From),
         l.SupplierId                = IF(FIND_IN_SET('supplier.id', v_mask),         NULLIF(p_supplier_id, ''),    l.SupplierId),
         l.contractline_baseDiscount = IF(FIND_IN_SET('base_discount', v_mask),       IFNULL(p_base_discount, 0),   l.contractline_baseDiscount),
         l.DiscountAdditional        = IF(FIND_IN_SET('discount_additional', v_mask), p_discount_add,               l.DiscountAdditional),
         l.contractline_baseprice    = IF(FIND_IN_SET('base_price', v_mask),          p_base_price,                 l.contractline_baseprice),
         l.contractline_PreviousId   = IF(FIND_IN_SET('previous_id', v_mask),         NULLIF(p_previous_id, 0),     l.contractline_PreviousId),
         l.update_at     = NOW(),
         l.update_by     = p_user_by,
         l.update_userid = NULLIF(p_user_id, 0)
   WHERE l.contractline_id = p_id;

  CALL hubtrade.Contract__RecalcSums(v_contract);
END