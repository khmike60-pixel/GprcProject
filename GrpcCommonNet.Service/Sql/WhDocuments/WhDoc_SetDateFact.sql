CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDoc_SetDateFact`(
  IN p_id        INT,
  IN p_date_fact DATETIME,      -- NULL — очистить
  IN p_user_id   INT,
  IN p_user_by   VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Фактическая дата исполнения: её указывают в ордере на отгрузку и на
-- поступление до исполнения. Это дата складских операций документа
-- (WhDoc__Post); не указана — операции датируются датой статуса EXECUTED.
--   * Только у отгрузки и поступления.
--   * Только в категориях CONFIRMED и INPROCESS. У исполненного документа
--     сначала откатывают статус.
--   * Не позже текущего момента.
--   * Своей транзакции нет.
-- Используется: WhDocumentRepository.UpdateAsync
-- ---------------------------------------------------------------------
  DECLARE v_type INT;
  DECLARE v_code VARCHAR(30);

  SELECT r.DocumentType_Id, s.DocumentStatus_Code INTO v_type, v_code
    FROM hubtrade.doc_registry r
    JOIN hubtrade.wh_documents d ON d.WhDocument_Id = r.Doc_Id
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
   WHERE r.Doc_Id = p_id
     FOR UPDATE;
  IF v_type IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;
  IF IFNULL(hubtrade.WhDoc__BaseCode(v_type), '') NOT IN ('Request_Shipment', 'Request_Input') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Фактическая дата указывается только у отгрузки и поступления';
  END IF;
  IF v_code = 'EXECUTED' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ исполнен: чтобы изменить фактическую дату, откатите статус';
  END IF;
  IF v_code NOT IN ('CONFIRMED', 'INPROCESS') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Фактическую дату можно указать только у подтверждённого документа';
  END IF;
  IF p_date_fact > NOW() THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Фактическая дата позже текущего момента';
  END IF;

  UPDATE hubtrade.wh_documents d
     SET d.WhDocument_DateFact = p_date_fact
   WHERE d.WhDocument_Id = p_id;

  -- отметка об изменении
  CALL hubtrade.Doc__Update(p_id, '', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, p_user_id, p_user_by);
END