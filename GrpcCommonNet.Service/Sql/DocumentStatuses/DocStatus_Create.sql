CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`DocStatus_Create`(
  IN  p_type_id INT,
  IN  p_code    VARCHAR(30),
  IN  p_name    VARCHAR(100),
  IN  p_short   VARCHAR(20),
  IN  p_order   INT,
  OUT p_id      INT)
begin
-- =====================================================================
-- Добавление статуса типу документа одной транзакцией.
--   * p_code пустой — небазовый статус (без кода, только для показа).
--     Иначе код должен быть в documentstatus_base и не повторяться у типа.
--   * p_order = 0 или NULL: для базового — порядок из справочника, если
--     он свободен, иначе следующий после максимального (+10).
--     Порядок уникален в пределах типа.
--   * Базовый статус копируется во все подчинённые типы, где такого кода
--     ещё нет (порядок тот же, если свободен, иначе после максимального).
--     Небазовый статус в подчинённые типы не копируется.
--     Переходы для нового статуса не создаются — их задают отдельно.
--   * Родитель (Parent_Status_Id) базового статуса — статус того же типа
--     с кодом documentstatus_base.Parent_Code. Статусы типа и подтипов,
--     чьим родителем по справочнику является новый код и у которых
--     родитель ещё не задан, получают новый статус родителем.
--     У небазового статуса родителя нет.
-- Результат: OUT p_id и одна строка — статус (s.*, IsBase).
-- Используется: DocumentStatusRepository.CreateAsync
-- =====================================================================
  DECLARE v_dummy INT;
  DECLARE v_code  VARCHAR(30);
  DECLARE v_order INT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  SET v_code = NULLIF(TRIM(p_code), '');
  IF COALESCE(TRIM(p_name), '') = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Укажите наименование статуса';
  END IF;
  IF v_code IS NOT NULL
     AND NOT EXISTS (SELECT 1 FROM cwatis.documentstatus_base WHERE DocumentStatus_Code = v_code) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Такого кода нет среди базовых статусов';
  END IF;

  START TRANSACTION;
  -- блокируем тип: поддерево не изменится, пока копируем статус
  SET v_dummy = (SELECT DocumentType_Id FROM cwatis.documenttypes
                  WHERE DocumentType_Id = p_type_id FOR UPDATE);
  IF v_dummy IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Тип документа не найден';
  END IF;
  IF v_code IS NOT NULL AND EXISTS (SELECT 1 FROM cwatis.documentstatuses
                                     WHERE DocumentType_id = p_type_id AND DocumentStatus_Code = v_code) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Статус с таким кодом уже есть у этого типа документа';
  END IF;

  SET v_order = NULLIF(p_order, 0);
  IF v_order IS NULL AND v_code IS NOT NULL THEN
    SET v_order = (SELECT DocumentStatus_Order FROM cwatis.documentstatus_base WHERE DocumentStatus_Code = v_code);
    IF EXISTS (SELECT 1 FROM cwatis.documentstatuses
                WHERE DocumentType_id = p_type_id AND DocumentStatus_Order = v_order) THEN
      SET v_order = NULL;
    END IF;
  END IF;
  IF v_order IS NULL THEN
    SET v_order = (SELECT COALESCE(MAX(DocumentStatus_Order), 0) + 10
                     FROM cwatis.documentstatuses WHERE DocumentType_id = p_type_id);
  ELSEIF EXISTS (SELECT 1 FROM cwatis.documentstatuses
                  WHERE DocumentType_id = p_type_id AND DocumentStatus_Order = v_order) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'У типа уже есть статус с таким порядком';
  END IF;

  INSERT INTO cwatis.documentstatuses
    (DocumentType_id, DocumentStatus_Code, DocumentStatus_Name, DocumentStatus_Short, DocumentStatus_Order)
  VALUES
    (p_type_id, v_code, TRIM(p_name), NULLIF(TRIM(p_short), ''), v_order);
  SET p_id = LAST_INSERT_ID();

  IF v_code IS NOT NULL THEN
    -- базовый статус — копия во все подчинённые типы, где такого кода ещё нет
    INSERT INTO cwatis.documentstatuses
      (DocumentType_id, DocumentStatus_Code, DocumentStatus_Name, DocumentStatus_Short, DocumentStatus_Order)
    WITH RECURSIVE sub AS (
      SELECT DocumentType_Id AS id FROM cwatis.documenttypes WHERE ParentId = p_type_id
      UNION ALL
      SELECT c.DocumentType_Id FROM cwatis.documenttypes c JOIN sub ON c.ParentId = sub.id
    )
    SELECT sub.id, v_code, TRIM(p_name), NULLIF(TRIM(p_short), ''),
           IF(EXISTS (SELECT 1 FROM cwatis.documentstatuses o
                       WHERE o.DocumentType_id = sub.id AND o.DocumentStatus_Order = v_order),
              (SELECT MAX(o.DocumentStatus_Order) + 10 FROM cwatis.documentstatuses o
                WHERE o.DocumentType_id = sub.id),
              v_order)
      FROM sub
     WHERE NOT EXISTS (SELECT 1 FROM cwatis.documentstatuses x
                        WHERE x.DocumentType_id = sub.id AND x.DocumentStatus_Code = v_code);

    -- родители по справочнику у статусов типа и подтипов, где родитель не задан
    UPDATE cwatis.documentstatuses s
      JOIN (WITH RECURSIVE sub AS (
              SELECT p_type_id AS id
              UNION ALL
              SELECT c.DocumentType_Id FROM cwatis.documenttypes c JOIN sub ON c.ParentId = sub.id
            )
            SELECT id FROM sub) t ON t.id = s.DocumentType_id
      JOIN cwatis.documentstatus_base b ON b.DocumentStatus_Code = s.DocumentStatus_Code
      JOIN cwatis.documentstatuses p    ON p.DocumentType_id = s.DocumentType_id
                                       AND p.DocumentStatus_Code = b.Parent_Code
       SET s.Parent_Status_Id = p.DocumentStatus_Id
     WHERE s.Parent_Status_Id IS NULL
       AND (s.DocumentStatus_Code = v_code OR b.Parent_Code = v_code);
  END IF;
  COMMIT;

  SELECT s.*, (s.DocumentStatus_Code IS NOT NULL) AS IsBase
    FROM cwatis.documentstatuses s
   WHERE s.DocumentStatus_Id = p_id;
END
