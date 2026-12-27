-- =====================================================================
-- 50t. Триггеры для таблиц, скопированных в hubtrade скриптом 50
-- ---------------------------------------------------------------------
-- Копии 6 триггеров cwatis без изменения логики; cwatis. -> hubtrade.
--   contracts:          tr_contracts_before_update
--   contractlines:      tr_contractlines_before_insert,
--                       tr_contractlines_before_update,
--                       tr_contractlines_after_update
--   documentstatuses:   trg_documentstatuses_bu
--   wh_document_lines:  trg_wh_document_lines_bd
-- Выполнять после скрипта 50. Триггеры в cwatis не трогаются.
-- =====================================================================

SET NAMES utf8mb4;
SET @old_mode = @@SESSION.sql_mode;
SET SESSION sql_mode = 'STRICT_TRANS_TABLES';

DROP TRIGGER IF EXISTS hubtrade.tr_contracts_before_update;
DELIMITER $$
CREATE DEFINER=`khmike`@`%` TRIGGER hubtrade.tr_contracts_before_update
BEFORE UPDATE ON hubtrade.contracts FOR EACH ROW
BEGIN

    IF (ifnull(OLD.contract_BuyerId,0) != ifnull(NEW.contract_BuyerId,0)) THEN

        set new.contract_BuyerBAccountId = (SELECT ba.ID_M_BACCOUNT
        FROM global_db.m_bank_account ba
        LEFT JOIN global_db.m_bank_account_currency mbac
          ON mbac.ID_M_BACCOUNT = ba.ID_M_BACCOUNT
        WHERE ba.ID_M_SUBJ=new.contract_BuyerId and ba.Type=0 and mbac.IsMain and ba.IsSaleBuy=1 LIMIT 1);

        set new.contract_BuyerSignId = (SELECT es.ID_ENT_SIGN
        FROM global_db.m_entity_signing es
        WHERE es.ID_M_SUBJ=new.contract_BuyerId and es.IS_MAIN_SIGN and es.TYPE_SIGN=0 LIMIT 1);
        
    end if;
    IF (ifnull(OLD.contract_SellerId,0) != ifnull(NEW.contract_SellerId,0)) THEN

        set new.contract_SellerBAccountId = (SELECT ba.ID_M_BACCOUNT
        FROM global_db.m_bank_account ba
        LEFT JOIN global_db.m_bank_account_currency mbac
          ON mbac.ID_M_BACCOUNT = ba.ID_M_BACCOUNT
        WHERE ba.ID_M_SUBJ=new.contract_SellerId and ba.Type=0 and mbac.IsMain and ba.IsSaleBuy=1 LIMIT 1);

        set new.contract_SellerSignId = (SELECT es.ID_ENT_SIGN
        FROM global_db.m_entity_signing es
        WHERE es.ID_M_SUBJ=new.contract_SellerId and es.IS_MAIN_SIGN and es.TYPE_SIGN=0 LIMIT 1);
        
    end if;
END$$
DELIMITER ;

DROP TRIGGER IF EXISTS hubtrade.tr_contractlines_before_insert;
DELIMITER $$
CREATE DEFINER=`khmike`@`%` TRIGGER hubtrade.tr_contractlines_before_insert
BEFORE INSERT ON hubtrade.contractlines FOR EACH ROW
begin
	
	set NEW.contractline_amount = NEW.contractline_qty    * NEW.contractline_price;
	set NEW.contractline_sumvat = NEW.contractline_amount * NEW.contractline_vat_prc/100;
	set NEW.contractline_sum    = NEW.contractline_amount + NEW.contractline_sumvat;

end$$
DELIMITER ;

DROP TRIGGER IF EXISTS hubtrade.tr_contractlines_before_update;
DELIMITER $$
CREATE DEFINER=`khmike`@`%` TRIGGER hubtrade.tr_contractlines_before_update
BEFORE UPDATE ON hubtrade.contractlines FOR EACH ROW
BEGIN
	
	set new.contractline_amount = new.contractline_qty    * new.contractline_price;
	set new.contractline_sumvat = new.contractline_amount * new.contractline_vat_prc/100;
	set new.contractline_sum    = new.contractline_amount + new.contractline_sumvat; 

	if (new.contractline_qty <> old.contractline_qty or new.contractline_price <> old.contractline_price) 
	then
		if old.operation = "" 
		then
			set new.operation = "изменена";
		end if;
	end if;
	
END$$
DELIMITER ;

DROP TRIGGER IF EXISTS hubtrade.tr_contractlines_after_update;
DELIMITER $$
CREATE DEFINER=`khmike`@`%` TRIGGER hubtrade.tr_contractlines_after_update
AFTER UPDATE ON hubtrade.contractlines FOR EACH ROW
begin
	
	DECLARE total_sum DECIMAL(20,2) DEFAULT 0;
    DECLARE total_amount DECIMAL(20,2) DEFAULT 0;
    DECLARE total_sumvat DECIMAL(20,2) DEFAULT 0;

    -- Пересчитываем только если изменились поля, влияющие на суммы
    IF (NEW.contractline_qty <> OLD.contractline_qty OR
        NEW.contractline_price <> OLD.contractline_price OR
        NEW.contractline_amount <> OLD.contractline_amount OR
        NEW.IsVat <> OLD.IsVat OR
        NEW.contractline_vat_prc <> OLD.contractline_vat_prc OR
        NEW.contractline_sumvat <> OLD.contractline_sumvat OR
        NEW.contractline_sum <> OLD.contractline_sum) THEN
        
        -- Пересчитываем суммы для контракта
        IF NEW.contract_id IS NOT NULL THEN
            SELECT 
                COALESCE(SUM(cl.contractline_sum), 0),
                COALESCE(SUM(cl.contractline_amount), 0),
                COALESCE(SUM(cl.contractline_sumvat), 0)
            INTO 
                total_sum,
                total_amount,
                total_sumvat
            FROM contractlines cl
            WHERE 1 = 1 
        		and cl.contract_id = NEW.contract_id
        		and cl.operation != "удалена";
            
            UPDATE contracts c
            SET 
                c.Sum = total_sum,
                c.Amount = total_amount,
                c.SumVat = total_sumvat
            WHERE c.contract_id = NEW.contract_id;
        END IF;
    END IF;
	
end$$
DELIMITER ;

DROP TRIGGER IF EXISTS hubtrade.trg_documentstatuses_bu;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` TRIGGER hubtrade.trg_documentstatuses_bu
BEFORE UPDATE ON hubtrade.documentstatuses FOR EACH ROW
begin
  if coalesce(@ht_installer, 0) = 0
	and not (
         NEW.DocumentType_id <=> OLD.DocumentType_id
		and NEW.DocumentStatus_Code <=> OLD.DocumentStatus_Code
		and NEW.Parent_Status_Id <=> OLD.Parent_Status_Id
		and NEW.DocumentStatus_Order <=> OLD.DocumentStatus_Order) then
    signal sqlstate '45000' set
	MESSAGE_TEXT = 'У статуса пользователь может менять только название';
  END IF;
END$$
DELIMITER ;

DROP TRIGGER IF EXISTS hubtrade.trg_wh_document_lines_bd;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` TRIGGER hubtrade.trg_wh_document_lines_bd
BEFORE DELETE ON hubtrade.wh_document_lines FOR EACH ROW
begin
  if coalesce(@ht_installer, 0) = 0
     and not exists (select 1 from hubtrade.wh_documents d
                      where d.WhDocument_Id = OLD.WhDocument_Id
                        and d.Status_Code = 'DRAFT') then
    signal sqlstate '45000' set
    MESSAGE_TEXT = 'Удалить строку можно только у документа в статусе DRAFT';
  END IF;
END$$
DELIMITER ;

SET SESSION sql_mode = @old_mode;

-- Проверка: 6 триггеров
SELECT TRIGGER_NAME, EVENT_OBJECT_TABLE, ACTION_TIMING, EVENT_MANIPULATION
  FROM information_schema.TRIGGERS
 WHERE TRIGGER_SCHEMA = 'hubtrade'
 ORDER BY EVENT_OBJECT_TABLE, TRIGGER_NAME;
