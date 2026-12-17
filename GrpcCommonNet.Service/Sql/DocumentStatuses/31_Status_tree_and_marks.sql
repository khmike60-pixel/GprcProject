-- 31. Дерево статусов и отметки статусов документов
--
-- Модель:
--   * У каждого статуса типа есть родитель (Parent_Status_Id); у DRAFT родителя нет.
--     Для базовых статусов родитель задан в documentstatus_base.Parent_Code.
--   * У документа по одной строке отметки на каждый статус его типа.
--     Пустая строка (status_date IS NULL) — статус не установлен.
--     Установлены ровно статусы пути по дереву от DRAFT до текущего.
--   * status_date — дата вступления статуса в силу (вводит пользователь),
--     create_at / create_by / create_userid — когда и кем записано в БД.
--
-- Запускать один раз. Процедуры (WhDoc_Create, DocStatus_*, установка статусов)
-- меняются отдельными скриптами.

-- ---------------------------------------------------------------------
-- 1. Родитель в справочнике базовых статусов
-- ---------------------------------------------------------------------
ALTER TABLE cwatis.documentstatus_base
  ADD COLUMN Parent_Code varchar(30) NULL COMMENT 'Код родительского статуса; NULL — корень (DRAFT)' AFTER DocumentStatus_Code,
  ADD CONSTRAINT fk_docstatus_base_parent FOREIGN KEY (Parent_Code)
      REFERENCES cwatis.documentstatus_base (DocumentStatus_Code) ON UPDATE CASCADE;

UPDATE cwatis.documentstatus_base SET Parent_Code = 'DRAFT'     WHERE DocumentStatus_Code = 'CONFIRMED';
UPDATE cwatis.documentstatus_base SET Parent_Code = 'CONFIRMED' WHERE DocumentStatus_Code IN ('EXECUTED', 'REJECTED', 'CANCELLED');

-- ---------------------------------------------------------------------
-- 2. Родитель у статусов типов
-- ---------------------------------------------------------------------
ALTER TABLE cwatis.documentstatuses
  ADD COLUMN Parent_Status_Id int NULL COMMENT 'Родительский статус того же типа; NULL — корень (DRAFT)' AFTER DocumentType_id,
  ADD KEY ix_documentstatuses_parent (Parent_Status_Id),
  ADD CONSTRAINT fk_documentstatuses_parent FOREIGN KEY (Parent_Status_Id)
      REFERENCES cwatis.documentstatuses (DocumentStatus_Id) ON DELETE SET NULL;
-- SET NULL нужен для каскадного удаления всех статусов вместе с типом документа.
-- Отдельный статус-родитель не удаляет DocStatus_Delete (проверка в процедуре).

UPDATE cwatis.documentstatuses s
  JOIN cwatis.documentstatus_base b ON b.DocumentStatus_Code = s.DocumentStatus_Code
  JOIN cwatis.documentstatuses p    ON p.DocumentType_id = s.DocumentType_id
                                   AND p.DocumentStatus_Code = b.Parent_Code
   SET s.Parent_Status_Id = p.DocumentStatus_Id;

-- ---------------------------------------------------------------------
-- 3. Отметки складских документов
-- ---------------------------------------------------------------------
ALTER TABLE cwatis.whdocument_status_marks
  ADD COLUMN status_date datetime NULL COMMENT 'Дата вступления статуса в силу; NULL — статус не установлен' AFTER DocumentStatus_Id,
  MODIFY COLUMN create_at datetime NULL COMMENT 'Когда отметка записана в БД',
  COMMENT = 'Отметки статусов складского документа: по строке на каждый статус типа';

UPDATE cwatis.whdocument_status_marks SET status_date = create_at WHERE status_date IS NULL;

-- недостающие пустые строки
INSERT INTO cwatis.whdocument_status_marks (WhDocument_Id, DocumentStatus_Id)
SELECT d.WhDocument_Id, s.DocumentStatus_Id
  FROM cwatis.wh_documents d
  JOIN cwatis.documentstatuses s ON s.DocumentType_id = d.DocumentType_Id
 WHERE NOT EXISTS (SELECT 1 FROM cwatis.whdocument_status_marks m
                    WHERE m.WhDocument_Id = d.WhDocument_Id
                      AND m.DocumentStatus_Id = s.DocumentStatus_Id);

-- отметки приводятся к пути от DRAFT до текущего статуса:
--   на пути и пустая — заполняется датой и автором создания документа,
--   вне пути — очищается
UPDATE cwatis.whdocument_status_marks m
  JOIN (
    WITH RECURSIVE path AS (
      SELECT d.WhDocument_Id AS doc_id, s.DocumentStatus_Id AS st_id, s.Parent_Status_Id AS parent_id
        FROM cwatis.wh_documents d
        JOIN cwatis.documentstatuses s ON s.DocumentStatus_Id = d.DocumentStatus_Id
      UNION ALL
      SELECT path.doc_id, p.DocumentStatus_Id, p.Parent_Status_Id
        FROM path JOIN cwatis.documentstatuses p ON p.DocumentStatus_Id = path.parent_id
    )
    SELECT doc_id, st_id FROM path
  ) pa ON pa.doc_id = m.WhDocument_Id AND pa.st_id = m.DocumentStatus_Id
  JOIN cwatis.wh_documents d ON d.WhDocument_Id = m.WhDocument_Id
   SET m.status_date   = d.create_at,
       m.create_at     = d.create_at,
       m.create_by     = LEFT(d.create_by, 10),
       m.create_userid = d.create_userid
 WHERE m.status_date IS NULL;

UPDATE cwatis.whdocument_status_marks m
  LEFT JOIN (
    WITH RECURSIVE path AS (
      SELECT d.WhDocument_Id AS doc_id, s.DocumentStatus_Id AS st_id, s.Parent_Status_Id AS parent_id
        FROM cwatis.wh_documents d
        JOIN cwatis.documentstatuses s ON s.DocumentStatus_Id = d.DocumentStatus_Id
      UNION ALL
      SELECT path.doc_id, p.DocumentStatus_Id, p.Parent_Status_Id
        FROM path JOIN cwatis.documentstatuses p ON p.DocumentStatus_Id = path.parent_id
    )
    SELECT doc_id, st_id FROM path
  ) pa ON pa.doc_id = m.WhDocument_Id AND pa.st_id = m.DocumentStatus_Id
   SET m.status_date = NULL, m.create_at = NULL, m.create_by = NULL, m.create_userid = NULL
 WHERE pa.st_id IS NULL AND m.status_date IS NOT NULL;

-- ---------------------------------------------------------------------
-- 4. Отметки договоров
-- ---------------------------------------------------------------------
ALTER TABLE cwatis.contract_status_marks
  ADD COLUMN status_date datetime NULL COMMENT 'Дата вступления статуса в силу; NULL — статус не установлен' AFTER DocumentStatus_Id,
  MODIFY COLUMN create_at datetime NULL COMMENT 'Когда отметка записана в БД',
  COMMENT = 'Отметки статусов договора: по строке на каждый статус типа';

UPDATE cwatis.contract_status_marks SET status_date = create_at WHERE status_date IS NULL;

INSERT INTO cwatis.contract_status_marks (contract_id, DocumentStatus_Id)
SELECT c.contract_id, s.DocumentStatus_Id
  FROM cwatis.contracts c
  JOIN cwatis.documentstatuses cur ON cur.DocumentStatus_Id = c.DocumentStatus_Id
  JOIN cwatis.documentstatuses s   ON s.DocumentType_id = cur.DocumentType_id
 WHERE NOT EXISTS (SELECT 1 FROM cwatis.contract_status_marks m
                    WHERE m.contract_id = c.contract_id
                      AND m.DocumentStatus_Id = s.DocumentStatus_Id);

-- отметки приводятся к пути от DRAFT до текущего статуса:
--   на пути и пустая — заполняется датой и автором создания документа,
--   вне пути — очищается
UPDATE cwatis.contract_status_marks m
  JOIN (
    WITH RECURSIVE path AS (
      SELECT d.contract_id AS doc_id, s.DocumentStatus_Id AS st_id, s.Parent_Status_Id AS parent_id
        FROM cwatis.contracts d
        JOIN cwatis.documentstatuses s ON s.DocumentStatus_Id = d.DocumentStatus_Id
      UNION ALL
      SELECT path.doc_id, p.DocumentStatus_Id, p.Parent_Status_Id
        FROM path JOIN cwatis.documentstatuses p ON p.DocumentStatus_Id = path.parent_id
    )
    SELECT doc_id, st_id FROM path
  ) pa ON pa.doc_id = m.contract_id AND pa.st_id = m.DocumentStatus_Id
  JOIN cwatis.contracts d ON d.contract_id = m.contract_id
   SET m.status_date   = d.create_at,
       m.create_at     = d.create_at,
       m.create_by     = LEFT(d.create_by, 10),
       m.create_userid = d.create_userid
 WHERE m.status_date IS NULL;

UPDATE cwatis.contract_status_marks m
  LEFT JOIN (
    WITH RECURSIVE path AS (
      SELECT d.contract_id AS doc_id, s.DocumentStatus_Id AS st_id, s.Parent_Status_Id AS parent_id
        FROM cwatis.contracts d
        JOIN cwatis.documentstatuses s ON s.DocumentStatus_Id = d.DocumentStatus_Id
      UNION ALL
      SELECT path.doc_id, p.DocumentStatus_Id, p.Parent_Status_Id
        FROM path JOIN cwatis.documentstatuses p ON p.DocumentStatus_Id = path.parent_id
    )
    SELECT doc_id, st_id FROM path
  ) pa ON pa.doc_id = m.contract_id AND pa.st_id = m.DocumentStatus_Id
   SET m.status_date = NULL, m.create_at = NULL, m.create_by = NULL, m.create_userid = NULL
 WHERE pa.st_id IS NULL AND m.status_date IS NOT NULL;

-- ---------------------------------------------------------------------
-- 5. Проверка
-- ---------------------------------------------------------------------
-- статусы без родителя, кроме DRAFT (должно быть пусто)
SELECT DocumentType_id, DocumentStatus_Id, DocumentStatus_Code
  FROM cwatis.documentstatuses
 WHERE Parent_Status_Id IS NULL AND IFNULL(DocumentStatus_Code, '') <> 'DRAFT';

-- документы, у которых установленные отметки не совпадают с путём до текущего статуса (должно быть пусто)
WITH RECURSIVE path AS (
  SELECT d.WhDocument_Id AS doc_id, s.DocumentStatus_Id AS st_id, s.Parent_Status_Id AS parent_id
    FROM cwatis.wh_documents d
    JOIN cwatis.documentstatuses s ON s.DocumentStatus_Id = d.DocumentStatus_Id
  UNION ALL
  SELECT path.doc_id, p.DocumentStatus_Id, p.Parent_Status_Id
    FROM path JOIN cwatis.documentstatuses p ON p.DocumentStatus_Id = path.parent_id
)
SELECT m.WhDocument_Id, m.DocumentStatus_Id, m.status_date,
       (path.st_id IS NOT NULL) AS on_path
  FROM cwatis.whdocument_status_marks m
  LEFT JOIN path ON path.doc_id = m.WhDocument_Id AND path.st_id = m.DocumentStatus_Id
 WHERE (m.status_date IS NULL) = (path.st_id IS NOT NULL);
