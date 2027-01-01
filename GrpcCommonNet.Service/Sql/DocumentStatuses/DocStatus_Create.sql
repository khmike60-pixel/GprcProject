CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocStatus_Create`(
  IN  p_type_id INT,
  IN  p_code    VARCHAR(30),     -- категория: код базового статуса (обязательна)
  IN  p_name    VARCHAR(100),
  IN  p_short   VARCHAR(20),
  IN  p_order   INT,             -- 0/NULL — после последнего (+10)
  OUT p_id      INT)
begin
-- =====================================================================
-- Добавление дополнительного (не базового) статуса типу документа.
--   * Категория обязательна: код из documentstatus_base. Процедуры
--     документов обрабатывают статус по категории.
--   * Базовые статусы (6 на тип) создаются вместе с типом; здесь
--     создаётся только дополнительный (Is_Base = 0).
--   * Представлению статус не добавляется: у него статусы основного типа.
--   * Статус добавляется только этому типу (в подчинённые не копируется).
--     Переходы для него задаются отдельно.
--   * Порядок уникален в пределах типа.
--   * Проверенный или утверждённый тип не меняется (DocType__Changed).
-- Результат: OUT p_id и одна строка — статус (как DocStatus_GetByType).
-- Используется: DocumentStatusRepository.CreateAsync
-- =====================================================================
  DECLARE v_dummy INT;
  DECLARE v_base  INT;
  DECLARE v_code  VARCHAR(30) DEFAULT NULLIF(TRIM(p_code), '');
  DECLARE v_order INT DEFAULT NULLIF(p_order, 0);
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  IF COALESCE(TRIM(p_name), '') = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Укажите наименование статуса';
  END IF;
  IF v_code IS NULL OR NOT EXISTS (SELECT 1 FROM hubtrade.documentstatus_base WHERE DocumentStatus_Code = v_code) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Укажите категорию статуса (один из базовых статусов)';
  END IF;

  START TRANSACTION;
  SELECT DocumentType_Id, Base_Type_Id INTO v_dummy, v_base
    FROM hubtrade.documenttypes WHERE DocumentType_Id = p_type_id FOR UPDATE;
  IF v_dummy IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Тип документа не найден';
  END IF;
  IF v_base IS NOT NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'У представления нет своих статусов: статус добавляется основному типу';
  END IF;
  CALL hubtrade.DocType__Changed(p_type_id);

  IF v_order IS NULL THEN
    SET v_order = (SELECT COALESCE(MAX(DocumentStatus_Order), 0) + 10
                     FROM hubtrade.documentstatuses WHERE DocumentType_id = p_type_id);
  ELSEIF EXISTS (SELECT 1 FROM hubtrade.documentstatuses
                  WHERE DocumentType_id = p_type_id AND DocumentStatus_Order = v_order) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'У типа уже есть статус с таким порядком';
  END IF;

  INSERT INTO hubtrade.documentstatuses
    (DocumentType_id, DocumentStatus_Code, Is_Base, DocumentStatus_Name, DocumentStatus_Short, DocumentStatus_Order)
  VALUES
    (p_type_id, v_code, 0, TRIM(p_name), NULLIF(TRIM(p_short), ''), v_order);
  SET p_id = LAST_INSERT_ID();
  COMMIT;

  SELECT s.DocumentStatus_Id, s.DocumentType_id, s.DocumentStatus_Code, s.DocumentStatus_Name,
         s.DocumentStatus_Short, s.DocumentStatus_Order, s.Is_Base, s.Is_Base AS IsBase,
         s.DocumentStatus_Name AS Type_Name, s.DocumentStatus_Short AS Type_Short, 0 AS Has_View_Name
    FROM hubtrade.documentstatuses s
   WHERE s.DocumentStatus_Id = p_id;
END