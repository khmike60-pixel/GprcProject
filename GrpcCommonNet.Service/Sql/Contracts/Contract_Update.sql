CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Contract_Update`(
  IN p_id                 INT,
  IN p_mask               TEXT,
  IN p_type_id            INT,
  IN p_root_id            INT,
  IN p_previous_id        INT,
  IN p_seller_id          INT,
  IN p_seller_name        VARCHAR(255),
  IN p_seller_sign_id     INT,
  IN p_seller_baccount_id INT,
  IN p_buyer_id           INT,
  IN p_buyer_name         VARCHAR(255),
  IN p_buyer_sign_id      INT,
  IN p_buyer_baccount_id  INT,
  IN p_shipper_id         INT,
  IN p_shipper_name       VARCHAR(255),
  IN p_consignee_id       INT,
  IN p_consignee_name     VARCHAR(255),
  IN p_initiator_id       INT,
  IN p_initiator_name     VARCHAR(50),
  IN p_executor_id        INT,
  IN p_executor_name      VARCHAR(50),
  IN p_date               DATE,
  IN p_expiration_date    DATE,
  IN p_number             VARCHAR(255),
  IN p_name               VARCHAR(255),
  IN p_doc_name           VARCHAR(255),
  IN p_currency_id        INT,
  IN p_currency_pay_id    INT,
  IN p_amount             DECIMAL(20,2),
  IN p_sum_vat            DECIMAL(20,2),
  IN p_sum                DECIMAL(20,2),
  IN p_is_vat             TINYINT,
  IN p_vat_prc            DECIMAL(5,2),
  IN p_data               LONGTEXT,
  IN p_sd_id              INT,
  IN p_project_types      VARCHAR(20),
  IN p_templdoc_id        INT,
  IN p_comment            VARCHAR(255),
  IN p_sign_place_id      INT,
  IN p_user_id            INT,
  IN p_user_by            VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Изменение контракта по маске.
--   p_mask — изменяемые поля через запятую, прежние имена колонок
--     (как MappingContract): DocumentType_Id, contract_RootId,
--     contract_PreviousId, contract_SellerId, contract_SellerName,
--     contract_SellerSignId, contract_SellerBAccountId, contract_BuyerId,
--     contract_BuyerName, contract_BuyerSignId, contract_BuyerBAccountId,
--     contract_ShipperId, contract_ShipperName, contract_ConsigneeId,
--     contract_ConsigneeName, Initiator_Id, Initiator_Name, Executor_Id,
--     Executor_Name, contract_Date, contract_ExpirationDate,
--     contract_Number, contract_Name, contract_DocName, CurrencyId,
--     CurrencyPaymentId, Amount, SumVat, Sum, IsVat, VatPrc,
--     contract_data, SDid, ProjectTypes, TemplDoc_Id, Comment,
--     Contract_SignPlaceId. Аудит (create_*, update_*) из маски не
--     берётся: отметка об изменении — пользователь сервера.
--   * Смена продавца / покупателя: расчётный счёт — основной у нового
--     контрагента; подписант — переданный в маске (не 0), иначе основной.
--   * Суммы (Amount, SumVat, Sum) принимаются, только пока у контракта нет
--     строк; при строках итоги считаются по строкам и из маски не берутся.
--   * Тип (DocumentType_Id) — только тип вида CONTRACT с формой и только у
--     контракта в категории DRAFT; статус — базовый DRAFT нового типа.
--   * 0 в ссылках считается NULL. Своей транзакции нет.
-- Используется: ContractRepository.UpdateContractAsync
-- ---------------------------------------------------------------------
  DECLARE v_mask     TEXT DEFAULT REPLACE(IFNULL(p_mask, ''), ' ', '');
  DECLARE v_found    INT DEFAULT 0;
  DECLARE v_type     INT;
  DECLARE v_code     VARCHAR(30);
  DECLARE v_seller   INT;
  DECLARE v_buyer    INT;
  DECLARE v_new_type INT;
  DECLARE v_reg_mask TEXT DEFAULT '';

  SELECT 1, r.DocumentType_Id, s.DocumentStatus_Code, r.ContragentFrom_Id, r.ContragentTo_Id
    INTO v_found, v_type, v_code, v_seller, v_buyer
    FROM hubtrade.doc_registry r
    JOIN hubtrade.contracts c ON c.contract_id = r.Doc_Id
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
   WHERE r.Doc_Id = p_id
     FOR UPDATE;
  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Контракт не найден';
  END IF;

  -- тип
  SET v_new_type = NULLIF(p_type_id, 0);
  IF FIND_IN_SET('DocumentType_Id', v_mask) AND NOT (v_new_type <=> v_type) THEN
    IF v_code <> 'DRAFT' THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Тип можно изменить только у контракта в статусе «Черновик»';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM hubtrade.documenttypes t
                    WHERE t.DocumentType_Id = v_new_type AND t.Doc_Kind = 'CONTRACT'
                      AND t.Base_Type_Id IS NULL AND IFNULL(TRIM(t.DocumentType_Form), '') <> '') THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Новый тип не является типом контракта или для него не указана форма';
    END IF;
    UPDATE hubtrade.doc_registry r
       SET r.DocumentType_Id = v_new_type,
           r.DocumentStatus_Id = hubtrade.Doc__BaseStatusId(v_new_type, 'DRAFT')
     WHERE r.Doc_Id = p_id;
  END IF;

  -- общие поля реестра
  IF FIND_IN_SET('contract_Number', v_mask)   THEN SET v_reg_mask = CONCAT(v_reg_mask, ',number');          END IF;
  IF FIND_IN_SET('contract_Date', v_mask)     THEN SET v_reg_mask = CONCAT(v_reg_mask, ',date');            END IF;
  IF FIND_IN_SET('contract_SellerId', v_mask) THEN SET v_reg_mask = CONCAT(v_reg_mask, ',contragent_from'); END IF;
  IF FIND_IN_SET('contract_BuyerId', v_mask)  THEN SET v_reg_mask = CONCAT(v_reg_mask, ',contragent_to');   END IF;
  IF FIND_IN_SET('CurrencyId', v_mask)        THEN SET v_reg_mask = CONCAT(v_reg_mask, ',currency');        END IF;
  CALL hubtrade.Doc__Update(p_id, v_reg_mask, p_number, p_date, NULL, NULL,
                            p_seller_id, p_buyer_id, NULL, NULL, p_currency_id, p_user_id, p_user_by);

  -- ручные суммы — только без строк
  IF (FIND_IN_SET('Amount', v_mask) OR FIND_IN_SET('SumVat', v_mask) OR FIND_IN_SET('Sum', v_mask))
     AND NOT EXISTS (SELECT 1 FROM hubtrade.contractlines l WHERE l.contract_id = p_id) THEN
    UPDATE hubtrade.doc_registry r
       SET r.Sum_NoVat = IF(FIND_IN_SET('Amount', v_mask), IFNULL(p_amount, 0),  r.Sum_NoVat),
           r.Sum_Vat   = IF(FIND_IN_SET('SumVat', v_mask), IFNULL(p_sum_vat, 0), r.Sum_Vat),
           r.Sum_Total = IF(FIND_IN_SET('Sum', v_mask),    IFNULL(p_sum, 0),     r.Sum_Total)
     WHERE r.Doc_Id = p_id;
  END IF;

  UPDATE hubtrade.contracts c
     SET c.contract_RootId           = IF(FIND_IN_SET('contract_RootId', v_mask),           NULLIF(p_root_id, 0),            c.contract_RootId),
         c.contract_PreviousId       = IF(FIND_IN_SET('contract_PreviousId', v_mask),       NULLIF(p_previous_id, 0),        c.contract_PreviousId),
         c.contract_SellerName       = IF(FIND_IN_SET('contract_SellerName', v_mask),       p_seller_name,                   c.contract_SellerName),
         c.contract_SellerSignId     = IF(FIND_IN_SET('contract_SellerSignId', v_mask),     NULLIF(p_seller_sign_id, 0),     c.contract_SellerSignId),
         c.contract_SellerBAccountId = IF(FIND_IN_SET('contract_SellerBAccountId', v_mask), NULLIF(p_seller_baccount_id, 0), c.contract_SellerBAccountId),
         c.contract_BuyerName        = IF(FIND_IN_SET('contract_BuyerName', v_mask),        p_buyer_name,                    c.contract_BuyerName),
         c.contract_BuyerSignId      = IF(FIND_IN_SET('contract_BuyerSignId', v_mask),      NULLIF(p_buyer_sign_id, 0),      c.contract_BuyerSignId),
         c.contract_BuyerBAccountId  = IF(FIND_IN_SET('contract_BuyerBAccountId', v_mask),  NULLIF(p_buyer_baccount_id, 0),  c.contract_BuyerBAccountId),
         c.contract_ShipperId        = IF(FIND_IN_SET('contract_ShipperId', v_mask),        NULLIF(p_shipper_id, 0),         c.contract_ShipperId),
         c.contract_ShipperName      = IF(FIND_IN_SET('contract_ShipperName', v_mask),      p_shipper_name,                  c.contract_ShipperName),
         c.contract_ConsigneeId      = IF(FIND_IN_SET('contract_ConsigneeId', v_mask),      NULLIF(p_consignee_id, 0),       c.contract_ConsigneeId),
         c.contract_ConsigneeName    = IF(FIND_IN_SET('contract_ConsigneeName', v_mask),    p_consignee_name,                c.contract_ConsigneeName),
         c.Initiator_Id              = IF(FIND_IN_SET('Initiator_Id', v_mask),              NULLIF(p_initiator_id, 0),       c.Initiator_Id),
         c.Initiator_Name            = IF(FIND_IN_SET('Initiator_Name', v_mask),            p_initiator_name,                c.Initiator_Name),
         c.Executor_Id               = IF(FIND_IN_SET('Executor_Id', v_mask),               NULLIF(p_executor_id, 0),        c.Executor_Id),
         c.Executor_Name             = IF(FIND_IN_SET('Executor_Name', v_mask),             p_executor_name,                 c.Executor_Name),
         c.contract_ExpirationDate   = IF(FIND_IN_SET('contract_ExpirationDate', v_mask),   p_expiration_date,               c.contract_ExpirationDate),
         c.contract_Name             = IF(FIND_IN_SET('contract_Name', v_mask),             p_name,                          c.contract_Name),
         c.contract_DocName          = IF(FIND_IN_SET('contract_DocName', v_mask),          p_doc_name,                      c.contract_DocName),
         c.CurrencyPaymentId         = IF(FIND_IN_SET('CurrencyPaymentId', v_mask),         NULLIF(p_currency_pay_id, 0),    c.CurrencyPaymentId),
         c.IsVat                     = IF(FIND_IN_SET('IsVat', v_mask),                     p_is_vat,                        c.IsVat),
         c.VatPrc                    = IF(FIND_IN_SET('VatPrc', v_mask),                    p_vat_prc,                       c.VatPrc),
         c.contract_data             = IF(FIND_IN_SET('contract_data', v_mask),             NULLIF(p_data, ''),              c.contract_data),
         c.SDid                      = IF(FIND_IN_SET('SDid', v_mask),                      NULLIF(p_sd_id, 0),              c.SDid),
         c.ProjectTypes              = IF(FIND_IN_SET('ProjectTypes', v_mask),              NULLIF(p_project_types, ''),     c.ProjectTypes),
         c.TemplDoc_Id               = IF(FIND_IN_SET('TemplDoc_Id', v_mask),               NULLIF(p_templdoc_id, 0),        c.TemplDoc_Id),
         c.Comment                   = IF(FIND_IN_SET('Comment', v_mask),                   p_comment,                       c.Comment),
         c.Contract_SignPlaceId      = IF(FIND_IN_SET('Contract_SignPlaceId', v_mask),      NULLIF(p_sign_place_id, 0),      c.Contract_SignPlaceId)
   WHERE c.contract_id = p_id;

  -- смена продавца / покупателя: счёт — основной, подписант — переданный или основной
  IF FIND_IN_SET('contract_SellerId', v_mask) AND NOT (NULLIF(p_seller_id, 0) <=> v_seller) THEN
    UPDATE hubtrade.contracts c
       SET c.contract_SellerBAccountId = hubtrade.Contract__MainBAccount(NULLIF(p_seller_id, 0)),
           c.contract_SellerSignId     = IF(FIND_IN_SET('contract_SellerSignId', v_mask) AND NULLIF(p_seller_sign_id, 0) IS NOT NULL,
                                            p_seller_sign_id, hubtrade.Contract__MainSign(NULLIF(p_seller_id, 0)))
     WHERE c.contract_id = p_id;
  END IF;
  IF FIND_IN_SET('contract_BuyerId', v_mask) AND NOT (NULLIF(p_buyer_id, 0) <=> v_buyer) THEN
    UPDATE hubtrade.contracts c
       SET c.contract_BuyerBAccountId = hubtrade.Contract__MainBAccount(NULLIF(p_buyer_id, 0)),
           c.contract_BuyerSignId     = IF(FIND_IN_SET('contract_BuyerSignId', v_mask) AND NULLIF(p_buyer_sign_id, 0) IS NOT NULL,
                                           p_buyer_sign_id, hubtrade.Contract__MainSign(NULLIF(p_buyer_id, 0)))
     WHERE c.contract_id = p_id;
  END IF;
END