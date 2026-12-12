CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDocLine_Create`(
  IN  p_document_id INT,
  IN  p_order       INT,
  IN  p_good_id     INT,
  IN  p_name        VARCHAR(255),
  IN  p_unit_id     INT,
  IN  p_qty         DECIMAL(20,2),
  IN  p_price       DECIMAL(20,2),
  IN  p_amount      DECIMAL(20,2),
  IN  p_vat_prc     DECIMAL(5,2),
  IN  p_sum_vat     DECIMAL(20,2),
  IN  p_sum         DECIMAL(20,2),
  IN  p_comment     TEXT,
  IN  p_user_id     INT,
  IN  p_user_by     VARCHAR(50),
  OUT p_id          INT)
begin
-- ---------------------------------------------------------------------
-- Добавление одной строки складского документа.
--   * Добавлять можно только в документ в статусе DRAFT.
--   * p_order — номер строки, уникален в документе. 0 или NULL —
--     следующий после последнего.
--   * Суммы приходят готовыми из клиента и не пересчитываются.
--   * Своей транзакции нет: вызывается в транзакции репозитория.
-- Результат: p_id — Id новой строки.
-- Используется: WhDocumentRepository.CreateAsync, UpdateAsync
-- ---------------------------------------------------------------------
  DECLARE v_code  VARCHAR(30);
  DECLARE v_found INT DEFAULT 0;
  DECLARE v_order INT DEFAULT NULLIF(p_order, 0);

  SELECT 1, s.DocumentStatus_Code INTO v_found, v_code
    FROM cwatis.wh_documents d
    LEFT JOIN cwatis.documentstatuses s ON s.DocumentStatus_Id = d.DocumentStatus_Id
   WHERE d.WhDocument_Id = p_document_id;

  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;
  IF NOT (v_code <=> 'DRAFT') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Изменять строки можно только у документа в статусе DRAFT';
  END IF;
  IF NULLIF(p_good_id, 0) IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'В строке документа не указан товар';
  END IF;

  IF v_order IS NULL THEN
    SELECT IFNULL(MAX(l.WhDocLine_Order), 0) + 1 INTO v_order
      FROM cwatis.wh_document_lines l
     WHERE l.WhDocument_Id = p_document_id;
  ELSEIF EXISTS (SELECT 1 FROM cwatis.wh_document_lines l
                  WHERE l.WhDocument_Id = p_document_id AND l.WhDocLine_Order = v_order) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Строка с таким номером уже есть в документе';
  END IF;

  INSERT INTO cwatis.wh_document_lines
         (WhDocument_Id, WhDocLine_Order, MGoodGroupId, WhDocLine_Name, UnitId,
          WhDocLine_Qty, WhDocLine_Price, WhDocLine_Amount, WhDocLine_VatPrc,
          WhDocLine_SumVat, WhDocLine_Sum, WhDocLine_Comment,
          create_at, create_by, create_userid)
  VALUES (p_document_id, v_order, p_good_id, NULLIF(p_name, ''), NULLIF(p_unit_id, 0),
          IFNULL(p_qty, 0), p_price, p_amount, p_vat_prc,
          p_sum_vat, p_sum, NULLIF(p_comment, ''),
          NOW(), p_user_by, NULLIF(p_user_id, 0));

  SET p_id = LAST_INSERT_ID();
END
