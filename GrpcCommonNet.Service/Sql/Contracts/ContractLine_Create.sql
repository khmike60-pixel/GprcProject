CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`ContractLine_Create`(
  IN  p_contract_id   INT,
  IN  p_order         INT,
  IN  p_operation     VARCHAR(20),
  IN  p_name          VARCHAR(255),
  IN  p_good_id       INT,
  IN  p_unit_id       INT,
  IN  p_qty           DECIMAL(20,2),
  IN  p_price         DECIMAL(20,2),
  IN  p_is_vat        TINYINT,
  IN  p_vat_prc       DECIMAL(5,2),
  IN  p_comment       TEXT,
  IN  p_round         DECIMAL(10,4),
  IN  p_specification TINYINT,
  IN  p_added_from    VARCHAR(10),
  IN  p_supplier_id   TEXT,
  IN  p_base_discount DECIMAL(5,2),
  IN  p_discount_add  DECIMAL(5,2),
  IN  p_base_price    DECIMAL(20,2),
  IN  p_previous_id   INT,
  IN  p_user_id       INT,
  IN  p_user_by       VARCHAR(50),
  OUT p_id            INT)
begin
-- ---------------------------------------------------------------------
-- Добавление строки контракта.
--   * Суммы строки (без НДС, НДС, с НДС) считает триггер
--     tr_contractlines_before_insert из количества, цены и % НДС.
--   * Итоги контракта в реестре — по строкам (Contract__RecalcSums).
--   * Аудит — пользователь сервера. 0 в ссылках считается NULL.
--   * Своей транзакции нет.
-- Результат: p_id — Id строки.
-- Используется: ContractRepository.CreateContractLineAsync
-- ---------------------------------------------------------------------
  IF NOT EXISTS (SELECT 1 FROM hubtrade.contracts c WHERE c.contract_id = p_contract_id) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Контракт не найден';
  END IF;

  INSERT INTO hubtrade.contractlines
         (contract_id, contractline_order, operation, contractline_Name, rfr_MGoodGroupId, UnitId,
          contractline_qty, contractline_price, IsVat, contractline_vat_prc,
          Comment, RoundForLine, Specification, Added_From, SupplierId,
          contractline_baseDiscount, DiscountAdditional, contractline_baseprice, contractline_PreviousId,
          create_at, create_by, create_userid)
  VALUES (p_contract_id, p_order, IFNULL(p_operation, ''), p_name, NULLIF(p_good_id, 0), NULLIF(p_unit_id, 0),
          p_qty, p_price, IFNULL(p_is_vat, 0), p_vat_prc,
          p_comment, p_round, IFNULL(p_specification, 1), p_added_from, NULLIF(p_supplier_id, ''),
          IFNULL(p_base_discount, 0), p_discount_add, p_base_price, NULLIF(p_previous_id, 0),
          NOW(), p_user_by, NULLIF(p_user_id, 0));
  SET p_id = LAST_INSERT_ID();

  CALL hubtrade.Contract__RecalcSums(p_contract_id);
END