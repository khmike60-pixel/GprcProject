-- 32. Процедуры статусов по дереву (Parent_Status_Id) и отметкам status_date.
--     Требует скрипт 31. Триггеры не затрагиваются.
--     Новые:     WhDoc_SetStatuses, WhDoc_GetStatusMarks.
--     Изменены:  WhDoc_Create, DocStatus_Create, DocStatus__CopyFromParent, DocStatus_Delete.
--     WhDoc_SetStatus пока остаётся: её вызывает сервер до перехода на WhDoc_SetStatuses.

-- =====================================================================
-- WhDoc_GetStatusMarks
-- =====================================================================
DROP PROCEDURE IF EXISTS cwatis.WhDoc_GetStatusMarks;

DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDoc_GetStatusMarks`(
  IN p_id INT)
begin
-- ---------------------------------------------------------------------
-- Статусы складского документа для формы статусов. Два результата:
--   1. Все статусы типа документа в порядке сортировки с отметками:
--      status_date IS NULL — статус не установлен (строки отметки может
--      не быть: статус добавлен к типу позже документа).
--      IsCurrent = 1 — текущий статус документа.
--   2. Переходы между статусами типа (FromStatus_Id, ToStatus_Id).
-- Используется: WhDocumentRepository.GetStatusMarksAsync
-- ---------------------------------------------------------------------
  DECLARE v_type_id INT;

  SELECT d.DocumentType_Id INTO v_type_id
    FROM cwatis.wh_documents d
   WHERE d.WhDocument_Id = p_id;

  IF v_type_id IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;

  SELECT s.DocumentStatus_Id, s.Parent_Status_Id, s.DocumentStatus_Code,
         s.DocumentStatus_Name, s.DocumentStatus_Short, s.DocumentStatus_Order,
         m.status_date, m.create_at, m.create_by, m.create_userid,
         (s.DocumentStatus_Id = d.DocumentStatus_Id) AS IsCurrent
    FROM cwatis.wh_documents d
    JOIN cwatis.documentstatuses s ON s.DocumentType_id = d.DocumentType_Id
    LEFT JOIN cwatis.whdocument_status_marks m
           ON m.WhDocument_Id = d.WhDocument_Id AND m.DocumentStatus_Id = s.DocumentStatus_Id
   WHERE d.WhDocument_Id = p_id
   ORDER BY s.DocumentStatus_Order;

  SELECT t.FromStatus_Id, t.ToStatus_Id
    FROM cwatis.documentstatus_transitions t
    JOIN cwatis.documentstatuses f ON f.DocumentStatus_Id = t.FromStatus_Id
   WHERE f.DocumentType_id = v_type_id;
END$$
DELIMITER ;

-- =====================================================================
-- WhDoc_SetStatuses
-- =====================================================================
DROP PROCEDURE IF EXISTS cwatis.WhDoc_SetStatuses;

DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDoc_SetStatuses`(
  IN p_id                 INT,
  IN p_expected_status_id INT,
  IN p_steps              JSON,
  IN p_user_id            INT,
  IN p_user_by            VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Смена статусов складского документа последовательностью шагов.
--   p_expected_status_id — текущий статус, с которым открывалась форма.
--     Если документ уже в другом статусе — ошибка, ничего не пишется.
--   p_steps — [{"status_id": 201, "status_date": "2026-12-17 15:00:00"}, ...]
--     Каждый шаг — перевод в новый текущий статус S:
--       отметка статуса T — S = T; снятие отметки X — S = родитель X.
--   * Шаг разрешён, если есть переход из текущего статуса в S.
--   * Установлены ровно статусы пути по дереву (Parent_Status_Id)
--     от корня до S: пустые отметки пути заполняются датой шага
--     (create_at = NOW(), автор — p_user_*), отметки вне пути очищаются,
--     отметки на пути, заполненные раньше, не меняются.
--   * Дата шага: не позже текущего момента и не раньше даты последней
--     заполненной отметки пути. Если S уже отмечен (снятие отметки),
--     дата не используется.
--   * Своей транзакции нет: вызывается в транзакции репозитория.
-- Используется: WhDocumentRepository.SetStatusesAsync
-- ---------------------------------------------------------------------
  DECLARE v_type_id   INT;
  DECLARE v_cur_id    INT;
  DECLARE v_to_id     INT;
  DECLARE v_to_name   VARCHAR(100);
  DECLARE v_cur_name  VARCHAR(100);
  DECLARE v_date      DATETIME;
  DECLARE v_prev_date DATETIME;
  DECLARE v_to_marked TINYINT;
  DECLARE v_path      TEXT;
  DECLARE v_msg       VARCHAR(255);
  DECLARE v_n         INT;
  DECLARE v_i         INT DEFAULT 0;

  SELECT d.DocumentType_Id, d.DocumentStatus_Id INTO v_type_id, v_cur_id
    FROM cwatis.wh_documents d
   WHERE d.WhDocument_Id = p_id
     FOR UPDATE;

  IF v_type_id IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;

  IF NOT (v_cur_id <=> p_expected_status_id) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Статус документа изменён другим пользователем. Обновите данные';
  END IF;

  IF p_steps IS NULL OR JSON_TYPE(p_steps) <> 'ARRAY' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неверный список шагов смены статуса';
  END IF;

  SET v_n = JSON_LENGTH(p_steps);

  WHILE v_i < v_n DO
    SELECT j.status_id, j.status_date INTO v_to_id, v_date
      FROM JSON_TABLE(p_steps, '$[*]' COLUMNS (
             n           FOR ORDINALITY,
             status_id   INT      PATH '$.status_id',
             status_date DATETIME PATH '$.status_date')) j
     WHERE j.n = v_i + 1;
    SET v_to_name = NULL;

    SELECT s.DocumentStatus_Name INTO v_to_name
      FROM cwatis.documentstatuses s
     WHERE s.DocumentStatus_Id = v_to_id
       AND s.DocumentType_id = v_type_id;

    IF v_to_name IS NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Статус не относится к типу документа';
    END IF;

    IF v_to_id = v_cur_id THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ уже в этом статусе';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM cwatis.documentstatus_transitions t
                    WHERE t.FromStatus_Id = v_cur_id AND t.ToStatus_Id = v_to_id) THEN
      SELECT s.DocumentStatus_Name INTO v_cur_name
        FROM cwatis.documentstatuses s
       WHERE s.DocumentStatus_Id = v_cur_id;
      SET v_msg = CONCAT('Переход из статуса «', IFNULL(v_cur_name, '—'),
                         '» в «', v_to_name, '» не разрешён');
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;

    -- путь по дереву от S до корня
    WITH RECURSIVE path AS (
      SELECT s.DocumentStatus_Id AS id, s.Parent_Status_Id AS parent_id
        FROM cwatis.documentstatuses s
       WHERE s.DocumentStatus_Id = v_to_id
      UNION ALL
      SELECT p.DocumentStatus_Id, p.Parent_Status_Id
        FROM path JOIN cwatis.documentstatuses p ON p.DocumentStatus_Id = path.parent_id
    )
    SELECT GROUP_CONCAT(id) INTO v_path FROM path;

    SET v_to_marked = EXISTS (SELECT 1 FROM cwatis.whdocument_status_marks m
                               WHERE m.WhDocument_Id = p_id
                                 AND m.DocumentStatus_Id = v_to_id
                                 AND m.status_date IS NOT NULL);

    IF NOT v_to_marked THEN
      IF v_date IS NULL THEN
        SET v_msg = CONCAT('Не указана дата статуса «', v_to_name, '»');
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
      END IF;
      IF v_date > NOW() THEN
        SET v_msg = CONCAT('Дата статуса «', v_to_name, '» позже текущего момента');
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
      END IF;

      SELECT MAX(m.status_date) INTO v_prev_date
        FROM cwatis.whdocument_status_marks m
       WHERE m.WhDocument_Id = p_id
         AND FIND_IN_SET(m.DocumentStatus_Id, v_path) > 0;

      IF v_date < v_prev_date THEN
        SET v_msg = CONCAT('Дата статуса «', v_to_name, '» раньше даты предыдущего статуса (',
                           DATE_FORMAT(v_prev_date, '%d.%m.%Y %H:%i'), ')');
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
      END IF;

      -- пустые отметки пути заполняются, заполненные не меняются
      -- (status_date присваивается последним: условие смотрит старое значение)
      INSERT INTO cwatis.whdocument_status_marks
             (WhDocument_Id, DocumentStatus_Id, create_at, create_by, create_userid, status_date)
      SELECT * FROM (
        SELECT p_id AS doc_id, s.DocumentStatus_Id AS st_id, NOW() AS create_at,
               LEFT(p_user_by, 10) AS create_by, NULLIF(p_user_id, 0) AS create_userid,
               v_date AS status_date
          FROM cwatis.documentstatuses s
         WHERE FIND_IN_SET(s.DocumentStatus_Id, v_path) > 0) AS n
      ON DUPLICATE KEY UPDATE
             create_at     = IF(whdocument_status_marks.status_date IS NULL, n.create_at,     whdocument_status_marks.create_at),
             create_by     = IF(whdocument_status_marks.status_date IS NULL, n.create_by,     whdocument_status_marks.create_by),
             create_userid = IF(whdocument_status_marks.status_date IS NULL, n.create_userid, whdocument_status_marks.create_userid),
             status_date   = IF(whdocument_status_marks.status_date IS NULL, n.status_date,   whdocument_status_marks.status_date);
    END IF;

    -- отметки вне пути очищаются
    UPDATE cwatis.whdocument_status_marks m
       SET m.status_date = NULL, m.create_at = NULL, m.create_by = NULL, m.create_userid = NULL
     WHERE m.WhDocument_Id = p_id
       AND m.status_date IS NOT NULL
       AND FIND_IN_SET(m.DocumentStatus_Id, v_path) = 0;

    SET v_cur_id = v_to_id;
    SET v_i = v_i + 1;
  END WHILE;

  IF v_n > 0 THEN
    UPDATE cwatis.wh_documents d
       SET d.DocumentStatus_Id = v_cur_id,
           d.update_at     = NOW(),
           d.update_by     = p_user_by,
           d.update_userid = NULLIF(p_user_id, 0)
     WHERE d.WhDocument_Id = p_id;
  END IF;
END$$
DELIMITER ;

-- =====================================================================
-- WhDoc_Create: отметки по всем статусам типа
-- =====================================================================
DROP PROCEDURE IF EXISTS cwatis.WhDoc_Create;

DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDoc_Create`(
  IN  p_type_id            INT,
  IN  p_number             VARCHAR(50),
  IN  p_date               DATE,
  IN  p_date_operation     DATETIME,
  IN  p_contragent_from_id INT,
  IN  p_contragent_to_id   INT,
  IN  p_location_from_id   INT,
  IN  p_location_to_id     INT,
  IN  p_is_own_transfer    TINYINT,
  IN  p_contract_id        INT,
  IN  p_request_id         INT,
  IN  p_basis_id           INT,
  IN  p_currency_id        INT,
  IN  p_comment            TEXT,
  IN  p_user_id            INT,
  IN  p_user_by            VARCHAR(50),
  OUT p_id                 INT)
begin
-- ---------------------------------------------------------------------
-- Создание заголовка складского документа.
--   * Создать документ можно только у типа с формой (DocumentType_Form),
--     в том числе у типа-группы.
--   * Документ создаётся в статусе DRAFT своего типа. В
--     whdocument_status_marks создаётся строка на каждый статус типа:
--     DRAFT заполнен (status_date = create_at = NOW()), остальные пустые.
--   * Заявка (p_request_id) должна быть документом типа 'Request_%'.
--     Если контракт не указан, он берётся из заявки.
--   * 0 в ссылках считается NULL.
--   * Своей транзакции нет: строки пишет репозиторий в той же транзакции
--     (WhDocLine_Create).
-- Результат: p_id — Id нового документа.
-- Используется: WhDocumentRepository.CreateAsync
-- ---------------------------------------------------------------------
  DECLARE v_draft_id    INT;
  DECLARE v_request_id  INT DEFAULT NULLIF(p_request_id, 0);
  DECLARE v_contract_id INT DEFAULT NULLIF(p_contract_id, 0);

  IF p_date IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указана дата документа';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM cwatis.documenttypes t
                  WHERE t.DocumentType_Id = p_type_id
                    AND IFNULL(TRIM(t.DocumentType_Form), '') <> '') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Для типа документа не указана форма: создать документ этого типа нельзя';
  END IF;

  SELECT s.DocumentStatus_Id INTO v_draft_id
    FROM cwatis.documentstatuses s
   WHERE s.DocumentType_id = p_type_id
     AND s.DocumentStatus_Code = 'DRAFT';

  IF v_draft_id IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'У типа документа нет статуса DRAFT';
  END IF;

  CALL cwatis.WhDoc__CheckRequest(v_request_id);

  IF v_contract_id IS NULL AND v_request_id IS NOT NULL THEN
    SELECT r.Contract_Id INTO v_contract_id
      FROM cwatis.wh_documents r
     WHERE r.WhDocument_Id = v_request_id;
  END IF;

  INSERT INTO cwatis.wh_documents
         (DocumentType_Id, DocumentStatus_Id, WhDocument_Number, WhDocument_Date,
          WhDocument_DateOperation, ContragentFrom_Id, ContragentTo_Id,
          LocationFrom_Id, LocationTo_Id, IsOwnTransfer, Contract_Id, Request_Id,
          Basis_Id, CurrencyId, WhDocument_Comment,
          create_at, create_by, create_userid)
  VALUES (p_type_id, v_draft_id, NULLIF(TRIM(p_number), ''), p_date,
          p_date_operation, NULLIF(p_contragent_from_id, 0), NULLIF(p_contragent_to_id, 0),
          NULLIF(p_location_from_id, 0), NULLIF(p_location_to_id, 0), IFNULL(p_is_own_transfer, 0),
          v_contract_id, v_request_id,
          NULLIF(p_basis_id, 0), NULLIF(p_currency_id, 0), NULLIF(p_comment, ''),
          NOW(), p_user_by, NULLIF(p_user_id, 0));

  SET p_id = LAST_INSERT_ID();

  INSERT INTO cwatis.whdocument_status_marks
         (WhDocument_Id, DocumentStatus_Id, status_date, create_at, create_by, create_userid)
  SELECT p_id, s.DocumentStatus_Id,
         IF(s.DocumentStatus_Id = v_draft_id, NOW(), NULL),
         IF(s.DocumentStatus_Id = v_draft_id, NOW(), NULL),
         IF(s.DocumentStatus_Id = v_draft_id, LEFT(p_user_by, 10), NULL),
         IF(s.DocumentStatus_Id = v_draft_id, NULLIF(p_user_id, 0), NULL)
    FROM cwatis.documentstatuses s
   WHERE s.DocumentType_id = p_type_id;
END$$
DELIMITER ;

-- =====================================================================
-- DocStatus_Create: родитель статуса
-- =====================================================================
DROP PROCEDURE IF EXISTS cwatis.DocStatus_Create;

DELIMITER $$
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
END$$
DELIMITER ;

-- =====================================================================
-- DocStatus__CopyFromParent: копируется и родитель статуса
-- =====================================================================
DROP PROCEDURE IF EXISTS cwatis.DocStatus__CopyFromParent;

DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`DocStatus__CopyFromParent`(
  IN p_type_id INT)
begin
-- ---------------------------------------------------------------------
-- Копирование статусов и переходов родителя в новый тип (внутренняя).
-- Вызывается только при создании типа (DocType_Create), внутри его
-- транзакции: у нового типа статусов ещё нет. Дальше копии независимы:
-- изменения у родителя на потомка не влияют.
-- Переходы и родители статусов (Parent_Status_Id) сопоставляются по
-- порядку статуса (он уникален в типе).
-- Тип в корне (без родителя) — ничего не делает.
-- ---------------------------------------------------------------------
  INSERT INTO cwatis.documentstatuses
    (DocumentType_id, DocumentStatus_Code, DocumentStatus_Name, DocumentStatus_Short, DocumentStatus_Order)
  SELECT n.DocumentType_Id, ps.DocumentStatus_Code, ps.DocumentStatus_Name,
         ps.DocumentStatus_Short, ps.DocumentStatus_Order
    FROM cwatis.documenttypes n
    JOIN cwatis.documentstatuses ps ON ps.DocumentType_id = n.ParentId
   WHERE n.DocumentType_Id = p_type_id;

  UPDATE cwatis.documentstatuses ns
    JOIN cwatis.documenttypes n     ON n.DocumentType_Id = ns.DocumentType_id
    JOIN cwatis.documentstatuses ps ON ps.DocumentType_id = n.ParentId
                                   AND ps.DocumentStatus_Order = ns.DocumentStatus_Order
    JOIN cwatis.documentstatuses pp ON pp.DocumentStatus_Id = ps.Parent_Status_Id
    JOIN cwatis.documentstatuses np ON np.DocumentType_id = n.DocumentType_Id
                                   AND np.DocumentStatus_Order = pp.DocumentStatus_Order
     SET ns.Parent_Status_Id = np.DocumentStatus_Id
   WHERE ns.DocumentType_id = p_type_id;

  INSERT INTO cwatis.documentstatus_transitions (FromStatus_Id, ToStatus_Id)
  SELECT nf.DocumentStatus_Id, nt.DocumentStatus_Id
    FROM cwatis.documenttypes n
    JOIN cwatis.documentstatuses pf ON pf.DocumentType_id = n.ParentId
    JOIN cwatis.documentstatus_transitions tr ON tr.FromStatus_Id = pf.DocumentStatus_Id
    JOIN cwatis.documentstatuses pt ON pt.DocumentStatus_Id = tr.ToStatus_Id
    JOIN cwatis.documentstatuses nf ON nf.DocumentType_id = n.DocumentType_Id
                                   AND nf.DocumentStatus_Order = pf.DocumentStatus_Order
    JOIN cwatis.documentstatuses nt ON nt.DocumentType_id = n.DocumentType_Id
                                   AND nt.DocumentStatus_Order = pt.DocumentStatus_Order
   WHERE n.DocumentType_Id = p_type_id;
END$$
DELIMITER ;

-- =====================================================================
-- DocStatus_Delete: пустые отметки не мешают удалению
-- =====================================================================
DROP PROCEDURE IF EXISTS cwatis.DocStatus_Delete;

DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`DocStatus_Delete`(
  IN p_ids TEXT)
begin
-- ---------------------------------------------------------------------
-- Удаление статусов по списку Id одним запросом.
--   p_ids — Id через запятую: '67,68'.
--   * Удаляется статус только этого типа: копии у подчинённых типов
--     независимы и остаются.
--   * Переходы из статуса и в него удаляются вместе с ним (CASCADE).
--   * Пустые отметки статуса (status_date IS NULL) удаляются: строки
--     отметки может не быть, это значит «не установлен».
--   * Не удаляется статус, который является родителем другого статуса.
--   * Не удаляется (его пропускает DELETE IGNORE, внешние ключи) статус,
--     который стоит у документов или установлен в их отметках.
--   * Id, которых нет в базе, считаются удалёнными.
-- Результат: DocumentStatus_Id неудалённых статусов.
-- Используется: DocumentStatusRepository.DeleteIdsAsync
-- ---------------------------------------------------------------------
  DECLARE v_ids  TEXT DEFAULT REPLACE(IFNULL(p_ids, ''), ' ', '');
  DECLARE v_free TEXT;

  IF v_ids <> '' AND v_ids NOT REGEXP '^[0-9]+(,[0-9]+)*$' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неверный список Id статусов';
  END IF;

  -- статусы без дочерних
  IF v_ids <> '' THEN
    SELECT IFNULL(GROUP_CONCAT(j.id), '') INTO v_free
      FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
     WHERE NOT EXISTS (SELECT 1 FROM cwatis.documentstatuses c WHERE c.Parent_Status_Id = j.id);
    SET v_ids = v_free;
  END IF;

  IF v_ids <> '' THEN
    DELETE FROM cwatis.whdocument_status_marks
     WHERE status_date IS NULL
       AND DocumentStatus_Id IN (
             SELECT j.id
               FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j);

    DELETE FROM cwatis.contract_status_marks
     WHERE status_date IS NULL
       AND DocumentStatus_Id IN (
             SELECT j.id
               FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j);

    DELETE IGNORE FROM cwatis.documentstatuses
     WHERE DocumentStatus_Id IN (
             SELECT j.id
               FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j);
  END IF;

  SELECT s.DocumentStatus_Id
    FROM JSON_TABLE(CONCAT('[', REPLACE(IFNULL(p_ids, ''), ' ', ''), ']'), '$[*]' COLUMNS (id INT PATH '$')) j
    JOIN cwatis.documentstatuses s ON s.DocumentStatus_Id = j.id;
END$$
DELIMITER ;
