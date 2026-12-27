CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Contract_Create`(
  IN  p_type_id            INT,
  IN  p_root_id            INT,
  IN  p_previous_id        INT,
  IN  p_seller_id          INT,
  IN  p_seller_name        VARCHAR(255),
  IN  p_seller_sign_id     INT,
  IN  p_buyer_id           INT,
  IN  p_buyer_name         VARCHAR(255),
  IN  p_buyer_sign_id      INT,
  IN  p_shipper_id         INT,
  IN  p_shipper_name       VARCHAR(255),
  IN  p_consignee_id       INT,
  IN  p_consignee_name     VARCHAR(255),
  IN  p_initiator_id       INT,
  IN  p_initiator_name     VARCHAR(50),
  IN  p_executor_id        INT,
  IN  p_executor_name      VARCHAR(50),
  IN  p_date               DATE,
  IN  p_expiration_date    DATE,
  IN  p_number             VARCHAR(255),
  IN  p_name               VARCHAR(255),
  IN  p_doc_name           VARCHAR(255),
  IN  p_currency_id        INT,
  IN  p_currency_pay_id    INT,
  IN  p_amount             DECIMAL(20,2),   -- сумма без НДС
  IN  p_sum_vat            DECIMAL(20,2),
  IN  p_sum                DECIMAL(20,2),   -- сумма с НДС
  IN  p_is_vat             TINYINT,
  IN  p_vat_prc            DECIMAL(5,2),
  IN  p_data               LONGTEXT,        -- JSON-текст
  IN  p_sd_id              INT,
  IN  p_project_types      VARCHAR(20),
  IN  p_templdoc_id        INT,
  IN  p_comment            VARCHAR(255),
  IN  p_sign_place_id      INT,
  IN  p_user_id            INT,
  IN  p_user_by            VARCHAR(50),
  OUT p_id                 INT)
begin
-- ---------------------------------------------------------------------
-- Создание контракта в базовом статусе DRAFT: строка реестра
-- (Doc__Register: вид CONTRACT, форма типа) + строка contracts с тем же Id.
--   * Продавец — ContragentFrom_Id, покупатель — ContragentTo_Id реестра.
--   * Расчётные счета продавца и покупателя — основные (как старый триггер).
--   * Подписант — переданный, иначе основной подписант контрагента.
--   * Суммы — ручные (пока у контракта нет строк).
--   * Аудит — пользователь сервера (p_user_id, p_user_by).
--   * 0 в ссылках считается NULL. Своей транзакции нет.
-- Результат: p_id — Id нового контракта.
-- Используется: ContractRepository.CreateContractAsync
-- ---------------------------------------------------------------------
  DECLARE v_seller INT DEFAULT NULLIF(p_seller_id, 0);
  DECLARE v_buyer  INT DEFAULT NULLIF(p_buyer_id, 0);

  CALL hubtrade.Doc__Register(p_type_id, 'CONTRACT', p_number, p_date, NULL, NULL,
                              v_seller, v_buyer, NULL, NULL, p_currency_id,
                              NULL, NULL, 0, p_user_id, p_user_by, p_id);
  CALL hubtrade.Doc__SetSums(p_id, p_amount, p_sum_vat, p_sum);

  INSERT INTO hubtrade.contracts
         (contract_id, contract_RootId, contract_PreviousId,
          contract_SellerName, contract_SellerSignId, contract_SellerBAccountId,
          contract_BuyerName, contract_BuyerSignId, contract_BuyerBAccountId,
          contract_ShipperId, contract_ShipperName, contract_ConsigneeId, contract_ConsigneeName,
          Initiator_Id, Initiator_Name, Executor_Id, Executor_Name,
          contract_ExpirationDate, contract_Name, contract_DocName, CurrencyPaymentId,
          IsVat, VatPrc, contract_data, SDid, ProjectTypes, TemplDoc_Id, Comment, Contract_SignPlaceId)
  VALUES (p_id, NULLIF(p_root_id, 0), NULLIF(p_previous_id, 0),
          p_seller_name, IFNULL(NULLIF(p_seller_sign_id, 0), hubtrade.Contract__MainSign(v_seller)), hubtrade.Contract__MainBAccount(v_seller),
          p_buyer_name,  IFNULL(NULLIF(p_buyer_sign_id, 0),  hubtrade.Contract__MainSign(v_buyer)),  hubtrade.Contract__MainBAccount(v_buyer),
          NULLIF(p_shipper_id, 0), p_shipper_name, NULLIF(p_consignee_id, 0), p_consignee_name,
          NULLIF(p_initiator_id, 0), p_initiator_name, NULLIF(p_executor_id, 0), p_executor_name,
          p_expiration_date, p_name, p_doc_name, NULLIF(p_currency_pay_id, 0),
          IFNULL(p_is_vat, 1), IFNULL(p_vat_prc, 12), NULLIF(p_data, ''), NULLIF(p_sd_id, 0),
          NULLIF(p_project_types, ''), NULLIF(p_templdoc_id, 0), p_comment, NULLIF(p_sign_place_id, 0));
END