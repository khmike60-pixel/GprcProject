CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`WhDoc__ReservePeriod`(
  p_doc_id INT) RETURNS varchar(40) CHARSET utf8mb4
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: период, в котором документ держит товар занятым на складе-
-- отправителе: 'начало,окончание' (ГГГГ-ММ-ДД чч:мм:сс, окончание не входит);
-- окончания ещё нет — 'начало,'. NULL — товар не занимался.
-- Определяется по статусам документа и их истории:
--   * Заявка на бронь — пока она в EXECUTED и идёт срок: начало — дата статуса,
--     но не раньше начала срока; окончание — день после срока, а если бронь
--     снята раньше — дата нового статуса. Снята отгрузкой, у которой фактическая
--     дата раньше, — эта дата.
--   * Отгрузка на другой склад — с подтверждения до приёма, отказа или отмены.
--   * Документ в DRAFT ничего не занимает, прочие документы — тоже.
-- Используется: WhDoc__IsReserved, WhStock_Operations
-- ---------------------------------------------------------------------
  DECLARE v_base     VARCHAR(100);
  DECLARE v_code     VARCHAR(30);
  DECLARE v_from     DATE;
  DECLARE v_to       DATE;
  DECLARE v_active   VARCHAR(30);        -- категории статусов, в которых товар занят
  DECLARE v_start_id INT;
  DECLARE v_start    DATETIME;
  DECLARE v_end      DATETIME;
  DECLARE v_ship     DATETIME;

  SET v_code = (SELECT s.DocumentStatus_Code
                  FROM hubtrade.doc_registry r
                  JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
                 WHERE r.Doc_Id = p_doc_id);
  SET v_base = (SELECT hubtrade.WhDoc__BaseCode(r.DocumentType_Id) FROM hubtrade.doc_registry r WHERE r.Doc_Id = p_doc_id);
  SET v_active = CASE v_base WHEN 'Request_Reserve' THEN 'EXECUTED'
                             WHEN 'Order_TransferOut' THEN 'CONFIRMED,INPROCESS' END;
  IF v_active IS NULL OR v_code IS NULL OR v_code = 'DRAFT' THEN
    RETURN NULL;
  END IF;

  -- последний вход в занятое состояние и выход из него
  SET v_start_id = (SELECT MAX(h.History_Id)
                      FROM hubtrade.document_status_history h
                      JOIN hubtrade.documentstatuses t ON t.DocumentStatus_Id = h.To_Status_Id
                      LEFT JOIN hubtrade.documentstatuses f ON f.DocumentStatus_Id = h.From_Status_Id
                     WHERE h.Doc_Id = p_doc_id
                       AND FIND_IN_SET(t.DocumentStatus_Code, v_active) > 0
                       AND FIND_IN_SET(IFNULL(f.DocumentStatus_Code, ''), v_active) = 0);
  SET v_start = (SELECT h.Status_Date FROM hubtrade.document_status_history h WHERE h.History_Id = v_start_id);
  IF v_start IS NULL THEN
    RETURN NULL;
  END IF;
  SET v_end = (SELECT h.Status_Date
                 FROM hubtrade.document_status_history h
                 JOIN hubtrade.documentstatuses t ON t.DocumentStatus_Id = h.To_Status_Id
                WHERE h.Doc_Id = p_doc_id AND h.History_Id > v_start_id
                  AND FIND_IN_SET(t.DocumentStatus_Code, v_active) = 0
                ORDER BY h.History_Id
                LIMIT 1);
  IF v_base = 'Request_Reserve' THEN
    IF v_end IS NOT NULL THEN
      SET v_ship = (SELECT MIN(d.WhDocument_DateFact)
                      FROM hubtrade.doc_registry r
                      JOIN hubtrade.wh_documents d ON d.WhDocument_Id = r.Doc_Id
                      JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
                     WHERE r.Basis_Id = p_doc_id
                       AND s.DocumentStatus_Code = 'EXECUTED'
                       AND hubtrade.WhDoc__BaseCode(r.DocumentType_Id) = 'Request_Shipment');
      SET v_end = LEAST(v_end, IFNULL(v_ship, v_end));
    END IF;
    -- срок брони
    SET v_from = (SELECT d.Reserve_Date_From FROM hubtrade.wh_documents d WHERE d.WhDocument_Id = p_doc_id);
    SET v_to   = (SELECT d.Reserve_Date_To   FROM hubtrade.wh_documents d WHERE d.WhDocument_Id = p_doc_id);
    SET v_start = GREATEST(v_start, IFNULL(CAST(v_from AS DATETIME), v_start));
    IF v_to IS NOT NULL THEN
      SET v_end = LEAST(IFNULL(v_end, CAST(v_to + INTERVAL 1 DAY AS DATETIME)), CAST(v_to + INTERVAL 1 DAY AS DATETIME));
    END IF;
  END IF;
  IF v_end <= v_start THEN
    RETURN NULL;
  END IF;
  RETURN CONCAT(DATE_FORMAT(v_start, '%Y-%m-%d %H:%i:%s'), ',', IFNULL(DATE_FORMAT(v_end, '%Y-%m-%d %H:%i:%s'), ''));
END