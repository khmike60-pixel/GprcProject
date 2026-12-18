-- 35. Действия по статусам складских документов (правила в таблице documentstatus_actions).
--     Требует скрипты 31–33. Триггеры не затрагиваются.
--
--     Таблица:   documentstatus_actions + правила для «Заявка на бронь» / «Ордер на бронь».
--     Процедуры: WhDoc__StatusStep        — один шаг смены статуса (вынесен из WhDoc_SetStatuses);
--                WhDoc__MoveToCode        — перевод документа в статус по коду (для действий);
--                WhDoc__CreateLinked      — создание связанного документа (ордер по заявке);
--                WhDoc__ApplyStatusActions — выполнение правил по изменившимся отметкам;
--                WhDoc_SetStatuses        — шаги + правила одной транзакцией.
--
--     Правила не порождают новых правил: действия вызывают WhDoc__StatusStep напрямую,
--     а правила выполняет только WhDoc_SetStatuses. Рекурсии процедур нет
--     (max_sp_recursion_depth не нужен).

-- =====================================================================
-- Таблица правил
-- =====================================================================
CREATE TABLE cwatis.documentstatus_actions (
  Action_Id          INT          NOT NULL AUTO_INCREMENT,
  DocumentType_Id    INT          NOT NULL COMMENT 'Тип документа, у которого меняется статус',
  Status_Code        VARCHAR(30)  NOT NULL COMMENT 'Код статуса (documentstatus_base)',
  Event              ENUM('SET','UNSET') NOT NULL COMMENT 'SET — статус отмечен, UNSET — отметка снята',
  Action             ENUM('CREATE_LINKED','SET_LINKED_STATUS','SET_BASIS_STATUS','DENY') NOT NULL
                     COMMENT 'CREATE_LINKED — создать документ Target_Type_Id (Request_Id = этот) в статусе Target_Status_Code; SET_LINKED_STATUS — перевести активные (не CANCELLED) документы Target_Type_Id с Request_Id = этот в Target_Status_Code; SET_BASIS_STATUS — перевести заявку-основание (Request_Id) в Target_Status_Code; DENY — запретить с сообщением Message',
  Target_Type_Id     INT          NULL     COMMENT 'Тип связанного документа (CREATE_LINKED, SET_LINKED_STATUS)',
  Target_Status_Code VARCHAR(30)  NULL     COMMENT 'Статус для связанного документа или основания',
  Number_Prefix      VARCHAR(20)  NULL     COMMENT 'CREATE_LINKED: номер = префикс + номер документа (нет номера — его Id)',
  Message            VARCHAR(100) NULL     COMMENT 'DENY: текст ошибки',
  Action_Order       INT          NOT NULL DEFAULT 10 COMMENT 'Порядок выполнения правил',
  Action_Comment     VARCHAR(255) NULL     COMMENT 'Пояснение',
  PRIMARY KEY (Action_Id),
  KEY ix_dsa_type_status (DocumentType_Id, Status_Code, Event),
  KEY ix_dsa_target_type (Target_Type_Id),
  KEY ix_dsa_status_code (Status_Code),
  KEY ix_dsa_target_code (Target_Status_Code),
  CONSTRAINT fk_dsa_type        FOREIGN KEY (DocumentType_Id)    REFERENCES cwatis.documenttypes (DocumentType_Id) ON DELETE CASCADE,
  CONSTRAINT fk_dsa_target_type FOREIGN KEY (Target_Type_Id)     REFERENCES cwatis.documenttypes (DocumentType_Id) ON DELETE CASCADE,
  CONSTRAINT fk_dsa_status      FOREIGN KEY (Status_Code)        REFERENCES cwatis.documentstatus_base (DocumentStatus_Code) ON UPDATE CASCADE,
  CONSTRAINT fk_dsa_target_code FOREIGN KEY (Target_Status_Code) REFERENCES cwatis.documentstatus_base (DocumentStatus_Code) ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3
  COMMENT='Действия при смене статуса документа (выполняет WhDoc_SetStatuses в своей транзакции)';

-- Правила «Заявка на бронь» (Request_Reserve) / «Ордер на бронь» (Order_Reserve)
INSERT INTO cwatis.documentstatus_actions
       (DocumentType_Id, Status_Code, Event, Action, Target_Type_Id, Target_Status_Code, Number_Prefix, Message, Action_Order, Action_Comment)
SELECT r.DocumentType_Id, x.status_code, x.event, x.action,
       IF(x.target = 'O', o.DocumentType_Id, NULL), x.target_code, x.prefix, x.message, x.ord, x.cmt
  FROM cwatis.documenttypes r
  JOIN cwatis.documenttypes o ON o.DocumentType_Code = 'Order_Reserve'
  JOIN (
        SELECT 'R' AS src, 'CONFIRMED' AS status_code, 'SET'   AS event, 'CREATE_LINKED'     AS action, 'O' AS target, 'CONFIRMED' AS target_code, 'O_' AS prefix, NULL AS message, 10 AS ord, 'Заявка подтверждена — создаётся ордер на бронь в том же статусе' AS cmt
        UNION ALL SELECT 'R', 'CONFIRMED', 'UNSET', 'SET_LINKED_STATUS', 'O', 'CANCELLED', NULL, NULL, 20, 'Заявка возвращена в черновик — ордер отменяется'
        UNION ALL SELECT 'R', 'REJECTED',  'SET',   'SET_LINKED_STATUS', 'O', 'CANCELLED', NULL, NULL, 30, 'Заявка отклонена — ордер отменяется'
        UNION ALL SELECT 'R', 'CANCELLED', 'SET',   'SET_LINKED_STATUS', 'O', 'CANCELLED', NULL, NULL, 40, 'Заявка прервана — ордер отменяется'
       ) x ON TRUE
 WHERE r.DocumentType_Code = 'Request_Reserve' AND x.src = 'R'
UNION ALL
SELECT o.DocumentType_Id, x.status_code, x.event, x.action, NULL, x.target_code, NULL, x.message, x.ord, x.cmt
  FROM cwatis.documenttypes o
  JOIN (
        SELECT 'EXECUTED' AS status_code, 'SET' AS event, 'SET_BASIS_STATUS' AS action, 'EXECUTED' AS target_code, NULL AS message, 10 AS ord, 'Бронь исполнена — заявка исполнена' AS cmt
        UNION ALL SELECT 'CANCELLED', 'SET',   'SET_BASIS_STATUS', 'CANCELLED', NULL, 20, 'Ордер отменён — заявка прервана'
        UNION ALL SELECT 'EXECUTED',  'UNSET', 'DENY',             NULL, 'Откат брони запрещён', 30, 'Откат исполненной брони пока запрещён'
       ) x ON TRUE
 WHERE o.DocumentType_Code = 'Order_Reserve';

-- =====================================================================
-- WhDoc__StatusStep — один шаг смены статуса
-- =====================================================================
DROP PROCEDURE IF EXISTS cwatis.WhDoc__StatusStep;

DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDoc__StatusStep`(
  IN p_id      INT,
  IN p_to_id   INT,
  IN p_date    DATETIME,
  IN p_user_id INT,
  IN p_user_by VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Служебная: один шаг смены статуса складского документа — перевод
-- в новый текущий статус S = p_to_id.
--   * S = текущий — изменение даты текущего статуса.
--   * Шаг разрешён, если есть переход из текущего статуса в S.
--   * Установлены ровно статусы пути по дереву (Parent_Status_Id) от корня
--     до S: пустые отметки пути заполняются датой шага (create_at = NOW(),
--     автор — p_user_*), отметки вне пути очищаются, заполненные раньше
--     отметки пути не меняются.
--   * Дата: не позже текущего момента и не раньше даты последней
--     заполненной отметки пути (для изменения даты — не раньше даты
--     родителя). Если S уже отмечен (снятие отметки), дата не используется.
--   * Аудит отметки: create_* — кто и когда перевёл в статус,
--     update_* — кто и когда последний раз менял дату статуса.
--   * Своей транзакции нет. Правила (documentstatus_actions) не выполняет.
-- Используется: WhDoc_SetStatuses, WhDoc__MoveToCode
-- ---------------------------------------------------------------------
  DECLARE v_type_id   INT;
  DECLARE v_cur_id    INT;
  DECLARE v_to_name   VARCHAR(100);
  DECLARE v_cur_name  VARCHAR(100);
  DECLARE v_prev_date DATETIME;
  DECLARE v_to_marked TINYINT;
  DECLARE v_path      TEXT;
  DECLARE v_msg       VARCHAR(255);

  SELECT d.DocumentType_Id, d.DocumentStatus_Id INTO v_type_id, v_cur_id
    FROM cwatis.wh_documents d
   WHERE d.WhDocument_Id = p_id
     FOR UPDATE;

  IF v_type_id IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;

  SELECT s.DocumentStatus_Name INTO v_to_name
    FROM cwatis.documentstatuses s
   WHERE s.DocumentStatus_Id = p_to_id
     AND s.DocumentType_id = v_type_id;

  IF v_to_name IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Статус не относится к типу документа';
  END IF;

  IF p_to_id = v_cur_id THEN
    -- изменение даты текущего статуса
    IF p_date IS NULL THEN
      SET v_msg = CONCAT('Не указана дата статуса «', v_to_name, '»');
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;
    IF p_date > NOW() THEN
      SET v_msg = CONCAT('Дата статуса «', v_to_name, '» позже текущего момента');
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;

    SELECT m.status_date INTO v_prev_date
      FROM cwatis.documentstatuses s
      JOIN cwatis.whdocument_status_marks m
        ON m.WhDocument_Id = p_id AND m.DocumentStatus_Id = s.Parent_Status_Id
     WHERE s.DocumentStatus_Id = v_cur_id;

    IF p_date < v_prev_date THEN
      SET v_msg = CONCAT('Дата статуса «', v_to_name, '» раньше даты предыдущего статуса (',
                         DATE_FORMAT(v_prev_date, '%d.%m.%Y %H:%i'), ')');
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;

    UPDATE cwatis.whdocument_status_marks m
       SET m.status_date   = p_date,
           m.update_at     = NOW(),
           m.update_by     = LEFT(p_user_by, 10),
           m.update_userid = NULLIF(p_user_id, 0)
     WHERE m.WhDocument_Id = p_id
       AND m.DocumentStatus_Id = v_cur_id
       AND NOT (m.status_date <=> p_date);
  ELSE
    IF NOT EXISTS (SELECT 1 FROM cwatis.documentstatus_transitions t
                    WHERE t.FromStatus_Id = v_cur_id AND t.ToStatus_Id = p_to_id) THEN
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
       WHERE s.DocumentStatus_Id = p_to_id
      UNION ALL
      SELECT p.DocumentStatus_Id, p.Parent_Status_Id
        FROM path JOIN cwatis.documentstatuses p ON p.DocumentStatus_Id = path.parent_id
    )
    SELECT GROUP_CONCAT(id) INTO v_path FROM path;

    SET v_to_marked = EXISTS (SELECT 1 FROM cwatis.whdocument_status_marks m
                               WHERE m.WhDocument_Id = p_id
                                 AND m.DocumentStatus_Id = p_to_id
                                 AND m.status_date IS NOT NULL);

    IF NOT v_to_marked THEN
      IF p_date IS NULL THEN
        SET v_msg = CONCAT('Не указана дата статуса «', v_to_name, '»');
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
      END IF;
      IF p_date > NOW() THEN
        SET v_msg = CONCAT('Дата статуса «', v_to_name, '» позже текущего момента');
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
      END IF;

      SELECT MAX(m.status_date) INTO v_prev_date
        FROM cwatis.whdocument_status_marks m
       WHERE m.WhDocument_Id = p_id
         AND FIND_IN_SET(m.DocumentStatus_Id, v_path) > 0;

      IF p_date < v_prev_date THEN
        SET v_msg = CONCAT('Дата статуса «', v_to_name, '» раньше даты предыдущего статуса (',
                           DATE_FORMAT(v_prev_date, '%d.%m.%Y %H:%i'), ')');
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
      END IF;

      -- пустые отметки пути заполняются, заполненные не меняются
      -- (status_date присваивается последним: условие смотрит старое значение)
      INSERT INTO cwatis.whdocument_status_marks
             (WhDocument_Id, DocumentStatus_Id, create_at, create_by, create_userid,
              update_at, update_by, update_userid, status_date)
      SELECT * FROM (
        SELECT p_id AS doc_id, s.DocumentStatus_Id AS st_id, NOW() AS create_at,
               LEFT(p_user_by, 10) AS create_by, NULLIF(p_user_id, 0) AS create_userid,
               NULL AS update_at, NULL AS update_by, NULL AS update_userid,
               p_date AS status_date
          FROM cwatis.documentstatuses s
         WHERE FIND_IN_SET(s.DocumentStatus_Id, v_path) > 0) AS n
      ON DUPLICATE KEY UPDATE
             create_at     = IF(whdocument_status_marks.status_date IS NULL, n.create_at,     whdocument_status_marks.create_at),
             create_by     = IF(whdocument_status_marks.status_date IS NULL, n.create_by,     whdocument_status_marks.create_by),
             create_userid = IF(whdocument_status_marks.status_date IS NULL, n.create_userid, whdocument_status_marks.create_userid),
             update_at     = IF(whdocument_status_marks.status_date IS NULL, NULL,            whdocument_status_marks.update_at),
             update_by     = IF(whdocument_status_marks.status_date IS NULL, NULL,            whdocument_status_marks.update_by),
             update_userid = IF(whdocument_status_marks.status_date IS NULL, NULL,            whdocument_status_marks.update_userid),
             status_date   = IF(whdocument_status_marks.status_date IS NULL, n.status_date,   whdocument_status_marks.status_date);
    END IF;

    -- отметки вне пути очищаются
    UPDATE cwatis.whdocument_status_marks m
       SET m.status_date = NULL, m.create_at = NULL, m.create_by = NULL, m.create_userid = NULL,
           m.update_at = NULL, m.update_by = NULL, m.update_userid = NULL
     WHERE m.WhDocument_Id = p_id
       AND m.status_date IS NOT NULL
       AND FIND_IN_SET(m.DocumentStatus_Id, v_path) = 0;
  END IF;

  UPDATE cwatis.wh_documents d
     SET d.DocumentStatus_Id = p_to_id,
         d.update_at     = NOW(),
         d.update_by     = p_user_by,
         d.update_userid = NULLIF(p_user_id, 0)
   WHERE d.WhDocument_Id = p_id;
END$$
DELIMITER ;

-- =====================================================================
-- WhDoc__MoveToCode — перевод документа в статус по коду (для действий)
-- =====================================================================
DROP PROCEDURE IF EXISTS cwatis.WhDoc__MoveToCode;

DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDoc__MoveToCode`(
  IN p_id      INT,
  IN p_code    VARCHAR(30),
  IN p_date    DATETIME,
  IN p_user_id INT,
  IN p_user_by VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Служебная: перевод складского документа в статус его типа с кодом
-- p_code одним шагом (WhDoc__StatusStep). Документ уже в этом статусе —
-- ничего не делает. Дата статуса — p_date, но не раньше даты текущего
-- статуса документа и не позже текущего момента.
-- Ошибки дополняются документом: «Ордер на бронь O_12: ...».
-- Используется: WhDoc__ApplyStatusActions, WhDoc__CreateLinked
-- ---------------------------------------------------------------------
  DECLARE v_type_id  INT;
  DECLARE v_cur_id   INT;
  DECLARE v_to_id    INT;
  DECLARE v_cur_date DATETIME;
  DECLARE v_date     DATETIME;
  DECLARE v_doc      VARCHAR(160);
  DECLARE v_text     VARCHAR(512);

  DECLARE EXIT HANDLER FOR SQLSTATE '45000'
  BEGIN
    GET DIAGNOSTICS CONDITION 1 v_text = MESSAGE_TEXT;
    SET v_text = LEFT(CONCAT(IFNULL(v_doc, 'Связанный документ'), ': ', v_text), 128);
    RESIGNAL SET MESSAGE_TEXT = v_text;
  END;

  SELECT d.DocumentType_Id, d.DocumentStatus_Id,
         CONCAT(t.DocumentType_Name, ' ', IFNULL(NULLIF(TRIM(d.WhDocument_Number), ''), CONCAT('№ ', d.WhDocument_Id)))
    INTO v_type_id, v_cur_id, v_doc
    FROM cwatis.wh_documents d
    JOIN cwatis.documenttypes t ON t.DocumentType_Id = d.DocumentType_Id
   WHERE d.WhDocument_Id = p_id;

  IF v_type_id IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;

  SELECT s.DocumentStatus_Id INTO v_to_id
    FROM cwatis.documentstatuses s
   WHERE s.DocumentType_id = v_type_id
     AND s.DocumentStatus_Code = p_code;

  IF v_to_id IS NULL THEN
    SET v_text = CONCAT('У типа документа нет статуса ', p_code);
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_text;
  END IF;

  IF v_to_id <> v_cur_id THEN
    SELECT m.status_date INTO v_cur_date
      FROM cwatis.whdocument_status_marks m
     WHERE m.WhDocument_Id = p_id
       AND m.DocumentStatus_Id = v_cur_id;

    SET v_date = IFNULL(p_date, NOW());
    IF v_cur_date IS NOT NULL AND v_cur_date > v_date THEN SET v_date = v_cur_date; END IF;
    IF v_date > NOW() THEN SET v_date = NOW(); END IF;
    CALL cwatis.WhDoc__StatusStep(p_id, v_to_id, v_date, p_user_id, p_user_by);
  END IF;
END$$
DELIMITER ;

-- =====================================================================
-- WhDoc__CreateLinked — создание связанного документа (ордер по заявке)
-- =====================================================================
DROP PROCEDURE IF EXISTS cwatis.WhDoc__CreateLinked;

DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDoc__CreateLinked`(
  IN  p_src_id    INT,
  IN  p_type_id   INT,
  IN  p_code      VARCHAR(30),
  IN  p_prefix    VARCHAR(20),
  IN  p_date      DATETIME,
  IN  p_user_id   INT,
  IN  p_user_by   VARCHAR(50),
  OUT p_id        INT)
begin
-- ---------------------------------------------------------------------
-- Служебная: документ типа p_type_id по документу p_src_id (заявке).
--   * У заявки может быть только один активный (не CANCELLED) документ
--     этого типа; есть — ошибка. Отменённые остаются в истории.
--   * Номер — p_prefix + номер заявки (нет номера — её Id); дата — сегодня;
--     дата операции, контрагенты, склады, перемещение, договор, валюта,
--     комментарий — из заявки; Request_Id = заявка. Строки копируются все.
--   * Статус: DRAFT с датой p_date, затем перевод в p_code с той же датой.
--   * Своей транзакции нет.
-- Используется: WhDoc__ApplyStatusActions (CREATE_LINKED)
-- ---------------------------------------------------------------------
  DECLARE v_active    VARCHAR(160);
  DECLARE v_number    VARCHAR(50);
  DECLARE v_type_name VARCHAR(255);
  DECLARE v_msg       VARCHAR(255);

  SELECT IFNULL(NULLIF(TRIM(d.WhDocument_Number), ''), CONCAT('№ ', d.WhDocument_Id)) INTO v_active
    FROM cwatis.wh_documents d
    JOIN cwatis.documentstatuses s ON s.DocumentStatus_Id = d.DocumentStatus_Id
   WHERE d.Request_Id = p_src_id
     AND d.DocumentType_Id = p_type_id
     AND IFNULL(s.DocumentStatus_Code, '') <> 'CANCELLED'
   LIMIT 1;

  IF v_active IS NOT NULL THEN
    SELECT t.DocumentType_Name INTO v_type_name
      FROM cwatis.documenttypes t WHERE t.DocumentType_Id = p_type_id;
    SET v_msg = LEFT(CONCAT('У заявки уже есть документ «', IFNULL(v_type_name, ''), '» ', v_active,
                            '. Сначала отмените его'), 128);
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  SELECT LEFT(CONCAT(IFNULL(p_prefix, ''), IFNULL(NULLIF(TRIM(d.WhDocument_Number), ''), d.WhDocument_Id)), 50)
    INTO v_number
    FROM cwatis.wh_documents d
   WHERE d.WhDocument_Id = p_src_id;

  INSERT INTO cwatis.wh_documents
         (DocumentType_Id, DocumentStatus_Id, WhDocument_Number, WhDocument_Date,
          WhDocument_DateOperation, ContragentFrom_Id, ContragentTo_Id,
          LocationFrom_Id, LocationTo_Id, IsOwnTransfer, Contract_Id, Request_Id,
          Basis_Id, CurrencyId, WhDocument_Comment,
          create_at, create_by, create_userid)
  SELECT p_type_id, ds.DocumentStatus_Id, v_number, CURDATE(),
         d.WhDocument_DateOperation, d.ContragentFrom_Id, d.ContragentTo_Id,
         d.LocationFrom_Id, d.LocationTo_Id, d.IsOwnTransfer, d.Contract_Id, d.WhDocument_Id,
         NULL, d.CurrencyId, d.WhDocument_Comment,
         NOW(), p_user_by, NULLIF(p_user_id, 0)
    FROM cwatis.wh_documents d
    JOIN cwatis.documentstatuses ds ON ds.DocumentType_id = p_type_id AND ds.DocumentStatus_Code = 'DRAFT'
   WHERE d.WhDocument_Id = p_src_id;

  IF ROW_COUNT() = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Связанный документ не создан: нет заявки или у типа нет статуса DRAFT';
  END IF;
  SET p_id = LAST_INSERT_ID();

  -- отметки: по строке на каждый статус типа, DRAFT — с датой p_date
  INSERT INTO cwatis.whdocument_status_marks
         (WhDocument_Id, DocumentStatus_Id, status_date, create_at, create_by, create_userid)
  SELECT p_id, s.DocumentStatus_Id,
         IF(s.DocumentStatus_Code = 'DRAFT', p_date, NULL),
         IF(s.DocumentStatus_Code = 'DRAFT', NOW(), NULL),
         IF(s.DocumentStatus_Code = 'DRAFT', LEFT(p_user_by, 10), NULL),
         IF(s.DocumentStatus_Code = 'DRAFT', NULLIF(p_user_id, 0), NULL)
    FROM cwatis.documentstatuses s
   WHERE s.DocumentType_id = p_type_id;

  -- строки
  INSERT INTO cwatis.wh_document_lines
         (WhDocument_Id, WhDocLine_Order, MGoodGroupId, WhDocLine_Name, UnitId,
          WhDocLine_Qty, WhDocLine_Price, WhDocLine_Amount, WhDocLine_VatPrc,
          WhDocLine_SumVat, WhDocLine_Sum, WhDocLine_Comment,
          create_at, create_by, create_userid)
  SELECT p_id, l.WhDocLine_Order, l.MGoodGroupId, l.WhDocLine_Name, l.UnitId,
         l.WhDocLine_Qty, l.WhDocLine_Price, l.WhDocLine_Amount, l.WhDocLine_VatPrc,
         l.WhDocLine_SumVat, l.WhDocLine_Sum, l.WhDocLine_Comment,
         NOW(), p_user_by, NULLIF(p_user_id, 0)
    FROM cwatis.wh_document_lines l
   WHERE l.WhDocument_Id = p_src_id
   ORDER BY l.WhDocLine_Order, l.WhDocLine_Id;

  IF p_code <> 'DRAFT' THEN
    CALL cwatis.WhDoc__MoveToCode(p_id, p_code, p_date, p_user_id, p_user_by);
  END IF;
END$$
DELIMITER ;

-- =====================================================================
-- WhDoc__ApplyStatusActions — правила по изменившимся отметкам
-- =====================================================================
DROP PROCEDURE IF EXISTS cwatis.WhDoc__ApplyStatusActions;

DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDoc__ApplyStatusActions`(
  IN p_id            INT,
  IN p_before_ids    TEXT,
  IN p_cleared_ids   TEXT,
  IN p_user_id       INT,
  IN p_user_by       VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Служебная: выполняет правила documentstatus_actions для документа p_id.
--   p_before_ids    — Id статусов, отмеченных до смены (через запятую);
--   p_cleared_ids   — Id статусов, отметки которых снимались в этой смене
--   (хотя бы на одном шаге). Снятая и поставленная заново отметка —
--   это и снятие, и установка.
--   SET   — статус отмечен сейчас, и до смены не был отмечен (или отмечен заново);
--   UNSET — был отмечен до смены, и сейчас не отмечен (или отмечен заново).
--   Сначала выполняются UNSET, затем SET; внутри — по Action_Order, Action_Id.
--   Дата для связанных документов — дата сработавшего статуса (SET)
--   или текущего статуса документа (UNSET).
--   Действия правил новых правил не порождают.
--   Своей транзакции нет.
-- Используется: WhDoc_SetStatuses
-- ---------------------------------------------------------------------
  DECLARE v_type_id     INT;
  DECLARE v_cur_id      INT;
  DECLARE v_request_id  INT;
  DECLARE v_actions     TEXT;
  DECLARE v_action_id   INT;
  DECLARE v_status_id   INT;
  DECLARE v_event       VARCHAR(10);
  DECLARE v_action      VARCHAR(30);
  DECLARE v_target_type INT;
  DECLARE v_target_code VARCHAR(30);
  DECLARE v_prefix      VARCHAR(20);
  DECLARE v_message     VARCHAR(100);
  DECLARE v_date        DATETIME;
  DECLARE v_linked_id   INT;
  DECLARE v_new_id      INT;
  DECLARE v_pos         INT DEFAULT 1;

  SELECT d.DocumentType_Id, d.DocumentStatus_Id, d.Request_Id
    INTO v_type_id, v_cur_id, v_request_id
    FROM cwatis.wh_documents d
   WHERE d.WhDocument_Id = p_id;

  SET p_before_ids    = IFNULL(p_before_ids, '');
  SET p_cleared_ids   = IFNULL(p_cleared_ids, '');

  SELECT GROUP_CONCAT(a.Action_Id ORDER BY a.Event = 'SET', a.Action_Order, a.Action_Id) INTO v_actions
    FROM cwatis.documentstatus_actions a
    JOIN cwatis.documentstatuses s
      ON s.DocumentType_id = a.DocumentType_Id AND s.DocumentStatus_Code = a.Status_Code
    LEFT JOIN cwatis.whdocument_status_marks m
      ON m.WhDocument_Id = p_id AND m.DocumentStatus_Id = s.DocumentStatus_Id AND m.status_date IS NOT NULL
   WHERE a.DocumentType_Id = v_type_id
     AND (   (a.Event = 'SET'
              AND m.DocumentStatus_Id IS NOT NULL
              AND (FIND_IN_SET(s.DocumentStatus_Id, p_before_ids) = 0
                   OR FIND_IN_SET(s.DocumentStatus_Id, p_cleared_ids) > 0))
          OR (a.Event = 'UNSET'
              AND FIND_IN_SET(s.DocumentStatus_Id, p_before_ids) > 0
              AND (m.DocumentStatus_Id IS NULL
                   OR FIND_IN_SET(s.DocumentStatus_Id, p_cleared_ids) > 0)));

  WHILE v_actions IS NOT NULL AND v_pos <= 1 + LENGTH(v_actions) - LENGTH(REPLACE(v_actions, ',', '')) DO
    SET v_action_id = CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(v_actions, ',', v_pos), ',', -1) AS UNSIGNED);
    SET v_pos = v_pos + 1;

    SELECT a.Event, a.Action, a.Target_Type_Id, a.Target_Status_Code, a.Number_Prefix, a.Message, s.DocumentStatus_Id
      INTO v_event, v_action, v_target_type, v_target_code, v_prefix, v_message, v_status_id
      FROM cwatis.documentstatus_actions a
      JOIN cwatis.documentstatuses s
        ON s.DocumentType_id = a.DocumentType_Id AND s.DocumentStatus_Code = a.Status_Code
     WHERE a.Action_Id = v_action_id;

    -- дата: сработавший статус (SET) или текущий статус (UNSET)
    SET v_date = NULL;
    SELECT m.status_date INTO v_date
      FROM cwatis.whdocument_status_marks m
     WHERE m.WhDocument_Id = p_id
       AND m.DocumentStatus_Id = IF(v_event = 'SET', v_status_id, v_cur_id);
    SET v_date = IFNULL(v_date, NOW());

    CASE v_action
      WHEN 'DENY' THEN
        SET v_message = IFNULL(v_message, 'Изменение статуса запрещено');
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_message;

      WHEN 'CREATE_LINKED' THEN
        CALL cwatis.WhDoc__CreateLinked(p_id, v_target_type, IFNULL(v_target_code, 'DRAFT'), v_prefix,
                                        v_date, p_user_id, p_user_by, v_new_id);

      WHEN 'SET_LINKED_STATUS' THEN
        -- все активные (не CANCELLED) связанные документы типа Target_Type_Id
        SET v_linked_id = 0;
        linked: LOOP
          SET v_new_id = NULL;
          SELECT MIN(d.WhDocument_Id) INTO v_new_id
            FROM cwatis.wh_documents d
            JOIN cwatis.documentstatuses s ON s.DocumentStatus_Id = d.DocumentStatus_Id
           WHERE d.Request_Id = p_id
             AND d.DocumentType_Id = v_target_type
             AND d.WhDocument_Id > v_linked_id
             AND IFNULL(s.DocumentStatus_Code, '') <> 'CANCELLED';
          IF v_new_id IS NULL THEN LEAVE linked; END IF;
          SET v_linked_id = v_new_id;
          CALL cwatis.WhDoc__MoveToCode(v_linked_id, v_target_code, v_date, p_user_id, p_user_by);
        END LOOP linked;

      WHEN 'SET_BASIS_STATUS' THEN
        IF v_request_id IS NOT NULL THEN
          CALL cwatis.WhDoc__MoveToCode(v_request_id, v_target_code, v_date, p_user_id, p_user_by);
        END IF;
    END CASE;
  END WHILE;
END$$
DELIMITER ;

-- =====================================================================
-- WhDoc_SetStatuses — шаги + правила одной транзакцией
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
--     Каждый шаг — перевод в новый текущий статус (WhDoc__StatusStep):
--       отметка статуса T — S = T; снятие отметки X — S = родитель X;
--       S = текущий — изменение даты текущего статуса.
--   После шагов выполняются правила documentstatus_actions по разнице
--   отмеченных статусов до и после (WhDoc__ApplyStatusActions): создание
--   ордера по заявке, перевод связанных документов, запреты.
--   Любая ошибка (в шагах или правилах) — откат всего.
--   * Своей транзакции нет: вызывается в транзакции репозитория.
-- Используется: WhDocumentRepository.SetStatusesAsync
-- ---------------------------------------------------------------------
  DECLARE v_type_id INT;
  DECLARE v_cur_id  INT;
  DECLARE v_before_ids  TEXT;
  DECLARE v_step_before TEXT;
  DECLARE v_cleared     TEXT DEFAULT '';
  DECLARE v_step_clear  TEXT;
  DECLARE v_to_id   INT;
  DECLARE v_date    DATETIME;
  DECLARE v_n       INT;
  DECLARE v_i       INT DEFAULT 0;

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
  IF v_n > 0 THEN
    -- отметки до смены (для правил)
    SELECT GROUP_CONCAT(m.DocumentStatus_Id) INTO v_before_ids
      FROM cwatis.whdocument_status_marks m
     WHERE m.WhDocument_Id = p_id AND m.status_date IS NOT NULL;

    WHILE v_i < v_n DO
      SET v_to_id = NULL, v_date = NULL;
      SELECT j.status_id, j.status_date INTO v_to_id, v_date
        FROM JSON_TABLE(p_steps, '$[*]' COLUMNS (
               n           FOR ORDINALITY,
               status_id   INT      PATH '$.status_id',
               status_date DATETIME PATH '$.status_date')) j
       WHERE j.n = v_i + 1;

      SELECT IFNULL(GROUP_CONCAT(m.DocumentStatus_Id), '') INTO v_step_before
        FROM cwatis.whdocument_status_marks m
       WHERE m.WhDocument_Id = p_id AND m.status_date IS NOT NULL;

      CALL cwatis.WhDoc__StatusStep(p_id, v_to_id, v_date, p_user_id, p_user_by);

      -- отметки, снятые этим шагом
      SELECT GROUP_CONCAT(m.DocumentStatus_Id) INTO v_step_clear
        FROM cwatis.whdocument_status_marks m
       WHERE m.WhDocument_Id = p_id AND m.status_date IS NULL
         AND FIND_IN_SET(m.DocumentStatus_Id, v_step_before) > 0;
      IF v_step_clear IS NOT NULL THEN
        SET v_cleared = CONCAT_WS(',', NULLIF(v_cleared, ''), v_step_clear);
      END IF;
      SET v_i = v_i + 1;
    END WHILE;

    CALL cwatis.WhDoc__ApplyStatusActions(p_id, v_before_ids, v_cleared, p_user_id, p_user_by);
  END IF;
END$$
DELIMITER ;
