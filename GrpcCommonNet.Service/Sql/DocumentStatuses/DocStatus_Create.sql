CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`DocStatus_Create`(
  IN  p_type_id  INT,
  IN  p_code     VARCHAR(30),
  IN  p_name     VARCHAR(100),
  IN  p_short    VARCHAR(20),
  IN  p_order    INT,
  OUT p_id       INT)
begin
-- =====================================================================
-- Добавление статуса типу документа одной транзакцией.
--   * Код обязателен и уникален в пределах типа; после создания не меняется.
--   * Статус копируется во все подчинённые типы, где кода ещё нет
--     (у потомка статусы родителя только дополняются).
--   * p_order = 0 или NULL — следующий после максимального у типа (+10).
-- Результат: OUT p_id и одна строка — статус типа (s.*, IsInherited).
-- Используется: DocumentStatusRepository.CreateAsync
-- =====================================================================
  DECLARE v_dummy INT;
  DECLARE v_order INT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  IF COALESCE(TRIM(p_name), '') = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Укажите наименование статуса';
  END IF;
  IF COALESCE(TRIM(p_code), '') = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Укажите код статуса';
  END IF;

  START TRANSACTION;
  -- блокируем тип: поддерево не изменится, пока копируем статус
  SET v_dummy = (SELECT DocumentType_Id FROM cwatis.documenttypes
                  WHERE DocumentType_Id = p_type_id FOR UPDATE);
  IF v_dummy IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Тип документа не найден';
  END IF;
  IF EXISTS (SELECT 1 FROM cwatis.documentstatuses
              WHERE DocumentType_id = p_type_id AND DocumentStatus_Code = TRIM(p_code)) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Статус с таким кодом уже есть у этого типа документа';
  END IF;

  SET v_order = NULLIF(p_order, 0);
  IF v_order IS NULL THEN
    SET v_order = (SELECT COALESCE(MAX(DocumentStatus_Order), 0) + 10
                     FROM cwatis.documentstatuses WHERE DocumentType_id = p_type_id);
  END IF;

  INSERT INTO cwatis.documentstatuses
    (DocumentType_id, DocumentStatus_Code, DocumentStatus_Name, DocumentStatus_Short, DocumentStatus_Order)
  VALUES
    (p_type_id, TRIM(p_code), TRIM(p_name), NULLIF(TRIM(p_short), ''), v_order);
  SET p_id = LAST_INSERT_ID();

  -- копия во все подчинённые типы, где такого кода ещё нет
  INSERT INTO cwatis.documentstatuses
    (DocumentType_id, DocumentStatus_Code, DocumentStatus_Name, DocumentStatus_Short, DocumentStatus_Order)
  WITH RECURSIVE sub AS (
    SELECT DocumentType_Id AS id FROM cwatis.documenttypes WHERE ParentId = p_type_id
    UNION ALL
    SELECT c.DocumentType_Id FROM cwatis.documenttypes c JOIN sub ON c.ParentId = sub.id
  )
  SELECT sub.id, s.DocumentStatus_Code, s.DocumentStatus_Name, s.DocumentStatus_Short, s.DocumentStatus_Order
    FROM sub
    JOIN cwatis.documentstatuses s ON s.DocumentStatus_Id = p_id
   WHERE NOT EXISTS (SELECT 1 FROM cwatis.documentstatuses x
                      WHERE x.DocumentType_id = sub.id
                        AND x.DocumentStatus_Code = s.DocumentStatus_Code);
  COMMIT;

  SELECT s.*, 0 AS IsInherited
    FROM cwatis.documentstatuses s
   WHERE s.DocumentStatus_Id = p_id;
END
