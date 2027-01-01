-- 78. Типы документов: «Проверить», «Утвердить» и «Перенос статусов».
--     * hubtrade.documenttypes — колонки Checked_UserId, Checked_By, Checked_Date
--       (для утверждения колонки Approved_* уже есть).
--     * Новые: DocType__Changed, DocType_SetState, DocStatus_Transfer.
--     * Изменены: DocType_Update, DocType_Move, DocType_Delete, DocStatus_Create,
--       DocStatus_Update, DocStatus_Delete, DocStatus_SetTransitions —
--       утверждённый тип не меняется, при изменении снимается проверка.
--     Данные и триггеры не меняются, статусы скрипт не переносит.
--     Скрипт можно выполнять повторно.

SET @ddl = IF((SELECT COUNT(*) FROM information_schema.COLUMNS
                WHERE TABLE_SCHEMA = 'hubtrade' AND TABLE_NAME = 'documenttypes' AND COLUMN_NAME = 'Checked_UserId') = 0,
  'ALTER TABLE hubtrade.documenttypes
     ADD COLUMN Checked_UserId INT NULL COMMENT ''Id пользователя, который проверил'' AFTER Approved_Date,
     ADD COLUMN Checked_By VARCHAR(50) NULL COMMENT ''Аббревиатура пользователя, который проверил'' AFTER Checked_UserId,
     ADD COLUMN Checked_Date DATETIME NULL COMMENT ''Проверено когда'' AFTER Checked_By',
  'DO 0');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

DROP PROCEDURE IF EXISTS hubtrade.DocType__Changed;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocType__Changed`(
  IN p_type_id INT)            -- тип или представление, который сейчас изменят
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: вызывается перед изменением типа документа, его статусов
-- или переходов.
--   * Утверждённый тип не меняется — ошибка.
--   * Проверка снимается: проверяли прежние значения.
-- Транзакцией не управляет.
-- Используется: DocType_Update, DocType_Move, DocStatus_Create,
--   DocStatus_Update, DocStatus_Delete, DocStatus_SetTransitions,
--   DocStatus_Transfer
-- ---------------------------------------------------------------------
  DECLARE v_msg VARCHAR(128) DEFAULT NULL;

  SELECT CONCAT('Тип «', LEFT(t.DocumentType_Name, 60), '» утверждён: сначала снимите утверждение') INTO v_msg
    FROM hubtrade.documenttypes t
   WHERE t.DocumentType_Id = p_type_id AND t.Approved_Date IS NOT NULL;
  IF v_msg IS NOT NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  UPDATE hubtrade.documenttypes t
     SET t.Checked_UserId = NULL,
         t.Checked_By     = NULL,
         t.Checked_Date   = NULL
   WHERE t.DocumentType_Id = p_type_id AND t.Checked_Date IS NOT NULL;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.DocType_SetState;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocType_SetState`(
  IN p_ids      TEXT,          -- Id типов через запятую: '4,10'
  IN p_checked  TINYINT,       -- 1 — проверить, 0 — снять проверку, NULL — не менять
  IN p_approved TINYINT,       -- 1 — утвердить, 0 — снять утверждение, NULL — не менять
  IN p_user_id  INT,           -- кто проверяет или утверждает
  IN p_user_by  VARCHAR(50))   -- его аббревиатура
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Проверка и утверждение типов документов (кнопки «Проверить» и
-- «Утвердить»; право на них проверяет клиент).
--   * Проверка и утверждение независимы: утвердить можно и без проверки.
--   * Если отметка уже стоит, её автор и дата не меняются.
--   * Утверждённый тип, его статусы и переходы закрыты для изменений
--     (DocType__Changed), сам тип не удаляется (DocType_Delete).
-- Результат: типы из списка (t.*, ParentName).
-- Используется: DocumentTypeRepository.SetStateAsync
-- ---------------------------------------------------------------------
  DECLARE v_ids TEXT DEFAULT REPLACE(IFNULL(p_ids, ''), ' ', '');
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  IF v_ids NOT REGEXP '^[0-9]+(,[0-9]+)*$' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неверный список Id типов документов';
  END IF;
  IF IFNULL(p_user_id, 0) <= 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не определён пользователь';
  END IF;

  START TRANSACTION;
  IF p_checked IS NOT NULL THEN
    UPDATE hubtrade.documenttypes t
       SET t.Checked_UserId = IF(p_checked <> 0, p_user_id, NULL),
           t.Checked_By     = IF(p_checked <> 0, p_user_by, NULL),
           t.Checked_Date   = IF(p_checked <> 0, NOW(), NULL)
     WHERE FIND_IN_SET(t.DocumentType_Id, v_ids) > 0
       AND (t.Checked_Date IS NOT NULL) <> (p_checked <> 0);
  END IF;

  IF p_approved IS NOT NULL THEN
    UPDATE hubtrade.documenttypes t
       SET t.Approved_UserId = IF(p_approved <> 0, p_user_id, NULL),
           t.Approved_By     = IF(p_approved <> 0, LEFT(p_user_by, 5), NULL),
           t.Approved_Date   = IF(p_approved <> 0, NOW(), NULL)
     WHERE FIND_IN_SET(t.DocumentType_Id, v_ids) > 0
       AND (t.Approved_Date IS NOT NULL) <> (p_approved <> 0);
  END IF;
  COMMIT;

  SELECT t.*, p.DocumentType_Name AS ParentName
    FROM hubtrade.documenttypes t
    LEFT JOIN hubtrade.documenttypes p ON p.DocumentType_Id = t.ParentId
   WHERE FIND_IN_SET(t.DocumentType_Id, v_ids) > 0
   ORDER BY t.Parents;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.DocType_Update;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocType_Update`(
  IN p_id                      INT,
  IN p_name                    VARCHAR(500),
  IN p_code                    VARCHAR(100),
  IN p_form                    VARCHAR(255),
  IN p_kind_id                 INT,
  IN p_contract_currency_type  TINYINT,
  IN p_country_currency_id     INT,
  IN p_data                    LONGTEXT,      -- JSON-текст; не тип JSON: MySql.Data не распознаёт JSON в параметрах процедур
  IN p_view_master             VARCHAR(256),
  IN p_view_detail             VARCHAR(256),
  IN p_is_default              TINYINT,
  IN p_is_contract             TINYINT,
  IN p_approved_user_id        INT,
  IN p_approved_by             VARCHAR(5),
  IN p_approved_date           DATETIME,
  IN p_doc_kind                VARCHAR(20))   -- вид документа; учитывается только у типа в корне
BEGIN
-- =====================================================================
-- Изменение атрибутов типа документа одной транзакцией.
-- НЕ меняет ParentId (перенос — DocType_Move).
-- Код обязателен и уникален (ключ uq_documenttypes_code).
-- Вид документа меняется только у типа в корне и переходит на всё
-- поддерево; если в поддереве есть документы — ошибка (DocType__SetKind).
-- У подчинённого типа p_doc_kind не учитывается (вид наследуется).
-- Утверждённый тип не меняется, проверка снимается (DocType__Changed).
-- p_approved_* не учитываются: утверждение — только DocType_SetState.
-- При смене названия пересчитывает Parents у всего поддерева.
-- Ссылочные параметры со значением 0 и пустые строки записываются как NULL.
-- Результат: одна строка — тип (t.*, ParentName).
-- Зависит от: DocType__RebuildSubtree, DocType__SetKind, DocType__Changed
-- Используется: DocumentTypeRepository.UpdateDocumentTypeAsync
-- =====================================================================
  DECLARE v_old_name VARCHAR(500);
  DECLARE v_parent   INT;
  DECLARE v_found    INT DEFAULT 0;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  IF COALESCE(TRIM(p_name), '') = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Укажите наименование типа документа';
  END IF;
  IF COALESCE(TRIM(p_code), '') = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Укажите код типа документа';
  END IF;
  IF EXISTS (SELECT 1 FROM hubtrade.documenttypes
              WHERE DocumentType_Code = TRIM(p_code) AND DocumentType_Id <> p_id) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Тип документа с таким кодом уже есть';
  END IF;

  START TRANSACTION;
  SELECT COUNT(*), MAX(DocumentType_Name), MAX(ParentId) INTO v_found, v_old_name, v_parent
    FROM hubtrade.documenttypes WHERE DocumentType_Id = p_id FOR UPDATE;
  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Тип документа не найден';
  END IF;
  CALL hubtrade.DocType__Changed(p_id);

  UPDATE hubtrade.documenttypes
     SET DocumentType_Name       = TRIM(p_name),
         DocumentType_Code       = TRIM(p_code),
         DocumentType_Form       = NULLIF(TRIM(p_form), ''),
         KindId                  = NULLIF(p_kind_id, 0),
         ContractCurrencyType_Id = NULLIF(p_contract_currency_type, 0),
         rfr_countryCurr_Id      = NULLIF(p_country_currency_id, 0),
         DocumentType_Data       = p_data,
         ViewMaster              = NULLIF(TRIM(p_view_master), ''),
         ViewDetail              = NULLIF(TRIM(p_view_detail), ''),
         DocumentType_IsDefault  = COALESCE(p_is_default, 0),
         IsContract              = COALESCE(p_is_contract, 0)
   WHERE DocumentType_Id = p_id;

  IF v_parent IS NULL THEN
    CALL hubtrade.DocType__SetKind(p_id, NULLIF(TRIM(p_doc_kind), ''));
  END IF;

  -- новое название — пересчитать Parents у узла и всех потомков
  IF NOT (TRIM(p_name) <=> v_old_name) THEN
    CALL hubtrade.DocType__RebuildSubtree(p_id);
  END IF;
  COMMIT;

  SELECT t.*, p.DocumentType_Name AS ParentName
    FROM hubtrade.documenttypes t
    LEFT JOIN hubtrade.documenttypes p ON p.DocumentType_Id = t.ParentId
   WHERE t.DocumentType_Id = p_id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.DocType_Move;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocType_Move`(IN p_id INT, IN p_new_parent_id INT)
begin
-- ---------------------------------------------------------------------
-- Перенос узла (со всем поддеревом) к другому родителю.
-- p_new_parent_id = NULL — в корень (вид документа поддерева остаётся).
-- Под новым родителем поддерево получает его вид документа; если вид
-- меняется, а в поддереве есть документы — перенос запрещён.
-- Статусы и переходы узла и поддерева не меняются.
-- Утверждённый тип не переносится, проверка снимается (DocType__Changed).
-- Зависит от: DocType__RebuildSubtree, DocType__SetKind, DocType__Changed
-- Используется: DocumentTypeRepository.MoveDocumentTypeAsync
-- ---------------------------------------------------------------------
  DECLARE v_dummy INT;
  DECLARE v_cycle INT;
  DECLARE v_kind  VARCHAR(20);
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  START TRANSACTION;
  SELECT DocumentType_Id, Doc_Kind INTO v_dummy, v_kind
    FROM hubtrade.documenttypes WHERE DocumentType_Id = p_id FOR UPDATE;
  IF v_dummy IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Тип документа не найден';
  END IF;
  CALL hubtrade.DocType__Changed(p_id);

  IF p_new_parent_id IS NOT NULL THEN
    SET v_dummy = NULL;
    SELECT DocumentType_Id, Doc_Kind INTO v_dummy, v_kind
      FROM hubtrade.documenttypes WHERE DocumentType_Id = p_new_parent_id FOR UPDATE;
    IF v_dummy IS NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Новый родительский тип не найден';
    END IF;

    -- новый родитель не может лежать внутри переносимого поддерева
    WITH RECURSIVE sub AS (
      SELECT DocumentType_Id AS id FROM hubtrade.documenttypes WHERE DocumentType_Id = p_id
      UNION ALL
      SELECT c.DocumentType_Id FROM hubtrade.documenttypes c JOIN sub ON c.ParentId = sub.id
    )
    SELECT COUNT(*) INTO v_cycle FROM sub WHERE id = p_new_parent_id;
    IF v_cycle > 0 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Нельзя перенести тип внутрь его собственного поддерева';
    END IF;
  END IF;

  UPDATE hubtrade.documenttypes SET ParentId = p_new_parent_id WHERE DocumentType_Id = p_id;
  CALL hubtrade.DocType__RebuildSubtree(p_id);
  CALL hubtrade.DocType__SetKind(p_id, v_kind);
  COMMIT;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.DocType_Delete;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocType_Delete`(IN p_ids TEXT)
begin
-- ---------------------------------------------------------------------
-- Удаление типов документов по списку Id одним запросом.
--   p_ids — Id через запятую: '120,121'.
--   * Удаляется только лист: тип с подчинёнными типами пропускает
--     DELETE IGNORE (внешний ключ fk_contracttypes_parent).
--     Подчинённые удаляются раньше родителя (по глубине в дереве),
--     поэтому родитель и его потомки из одного списка удаляются за раз.
--   * Статусы типа удаляются вместе с ним (CASCADE). Тип, на который
--     или на чьи статусы ссылаются документы, не удаляется (внешние ключи).
--   * Id, которых нет в базе, считаются удалёнными.
--   * Утверждённый тип не удаляется.
-- Результат: DocumentType_Id и Reason (причина, если известна) неудалённых типов.
-- Используется: DocumentTypeRepository.DeleteIdsAsync, DeleteByIdAsync
-- ---------------------------------------------------------------------
  DECLARE v_ids TEXT DEFAULT REPLACE(IFNULL(p_ids, ''), ' ', '');

  IF v_ids <> '' AND v_ids NOT REGEXP '^[0-9]+(,[0-9]+)*$' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неверный список Id типов документов';
  END IF;

  IF v_ids <> '' THEN
    -- глубина каждого типа из списка: число его предков
    DROP TEMPORARY TABLE IF EXISTS tmp_doctype_del;
    CREATE TEMPORARY TABLE tmp_doctype_del (id INT PRIMARY KEY, lvl INT NOT NULL);
    INSERT INTO tmp_doctype_del (id, lvl)
    WITH RECURSIVE up AS (
      SELECT d.DocumentType_Id AS id, d.ParentId AS parent_id, 0 AS lvl
        FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
        JOIN hubtrade.documenttypes d ON d.DocumentType_Id = j.id
      UNION ALL
      SELECT up.id, d.ParentId, up.lvl + 1
        FROM up
        JOIN hubtrade.documenttypes d ON d.DocumentType_Id = up.parent_id
    )
    SELECT id, MAX(lvl) FROM up GROUP BY id;

    DELETE IGNORE FROM hubtrade.documenttypes
     WHERE Approved_Date IS NULL
       AND DocumentType_Id IN (
             SELECT j.id
               FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j)
     ORDER BY (SELECT t.lvl FROM tmp_doctype_del t WHERE t.id = DocumentType_Id) DESC;

    DROP TEMPORARY TABLE IF EXISTS tmp_doctype_del;
  END IF;

  SELECT d.DocumentType_Id, IF(d.Approved_Date IS NULL, '', 'тип утверждён') AS Reason
    FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
    JOIN hubtrade.documenttypes d ON d.DocumentType_Id = j.id;
END
$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.DocStatus_Create;
DELIMITER $$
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
--   * Утверждённый тип не меняется, проверка снимается (DocType__Changed).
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
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.DocStatus_Update;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocStatus_Update`(
  IN p_id      INT,
  IN p_view_id INT,            -- 0/NULL или тип статуса — название у типа; представление — название в представлении
  IN p_name    VARCHAR(100),
  IN p_short   VARCHAR(20))
begin
-- ---------------------------------------------------------------------
-- Изменение названия статуса.
--   * У типа статуса: наименование и краткое наименование (обязательно
--     наименование). Категория, тип, базовость и порядок не меняются.
--   * В представлении (p_view_id — представление типа статуса): своё
--     название в doc_view_status_names; пустое наименование — своё
--     название удаляется (показывается название основного типа).
--   * Утверждённый тип (представление) не меняется, проверка снимается
--     (DocType__Changed).
-- Результат: одна строка — статус в типе / представлении p_view_id
-- (как DocStatus_GetByType).
-- Используется: DocumentStatusRepository.UpdateAsync
-- ---------------------------------------------------------------------
  DECLARE v_type INT;
  DECLARE v_view INT;
  DECLARE v_base INT;

  SELECT DocumentType_id INTO v_type FROM hubtrade.documentstatuses WHERE DocumentStatus_Id = p_id;
  IF v_type IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Статус документа не найден';
  END IF;
  SET v_view = IFNULL(NULLIF(p_view_id, 0), v_type);

  IF v_view = v_type THEN
    IF COALESCE(TRIM(p_name), '') = '' THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Укажите наименование статуса';
    END IF;
    CALL hubtrade.DocType__Changed(v_type);
    UPDATE hubtrade.documentstatuses
       SET DocumentStatus_Name  = TRIM(p_name),
           DocumentStatus_Short = NULLIF(TRIM(p_short), '')
     WHERE DocumentStatus_Id = p_id;
  ELSE
    SELECT Base_Type_Id INTO v_base FROM hubtrade.documenttypes WHERE DocumentType_Id = v_view;
    IF NOT (v_base <=> v_type) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Представление не относится к типу статуса';
    END IF;
    CALL hubtrade.DocType__Changed(v_view);
    IF COALESCE(TRIM(p_name), '') = '' THEN
      DELETE FROM hubtrade.doc_view_status_names WHERE View_Type_Id = v_view AND DocumentStatus_Id = p_id;
    ELSE
      INSERT INTO hubtrade.doc_view_status_names (View_Type_Id, DocumentStatus_Id, Status_Name, Status_Short)
      VALUES (v_view, p_id, TRIM(p_name), NULLIF(TRIM(p_short), ''))
      ON DUPLICATE KEY UPDATE Status_Name = VALUES(Status_Name), Status_Short = VALUES(Status_Short);
    END IF;
  END IF;

  SELECT s.DocumentStatus_Id, s.DocumentType_id, s.DocumentStatus_Code,
         IFNULL(n.Status_Name, s.DocumentStatus_Name) AS DocumentStatus_Name,
         IFNULL(n.Status_Short, s.DocumentStatus_Short) AS DocumentStatus_Short,
         s.DocumentStatus_Order, s.Is_Base, s.Is_Base AS IsBase,
         s.DocumentStatus_Name AS Type_Name, s.DocumentStatus_Short AS Type_Short,
         (n.View_Type_Id IS NOT NULL) AS Has_View_Name
    FROM hubtrade.documentstatuses s
    LEFT JOIN hubtrade.doc_view_status_names n
           ON n.View_Type_Id = v_view AND n.DocumentStatus_Id = s.DocumentStatus_Id
   WHERE s.DocumentStatus_Id = p_id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.DocStatus_Delete;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocStatus_Delete`(
  IN p_ids TEXT)
begin
-- ---------------------------------------------------------------------
-- Удаление дополнительных статусов по списку Id.
--   p_ids — Id через запятую: '67,68'.
--   * Базовый статус (Is_Base = 1) не удаляется.
--   * Переходы и названия в представлениях удаляются вместе со статусом
--     (CASCADE).
--   * Статус, который стоит у документов или есть в их истории, не
--     удаляется (его пропускает DELETE IGNORE, внешние ключи).
--   * Статусы утверждённого типа не удаляются, проверка типа снимается
--     (DocType__Changed).
--   * Id, которых нет в базе, считаются удалёнными.
-- Результат: DocumentStatus_Id неудалённых статусов.
-- Используется: DocumentStatusRepository.DeleteIdsAsync
-- ---------------------------------------------------------------------
  DECLARE v_ids  TEXT DEFAULT REPLACE(IFNULL(p_ids, ''), ' ', '');
  DECLARE v_type INT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  IF v_ids <> '' AND v_ids NOT REGEXP '^[0-9]+(,[0-9]+)*$' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неверный список Id статусов';
  END IF;

  IF v_ids <> '' THEN
    START TRANSACTION;
    SELECT MIN(s.DocumentType_id) INTO v_type
      FROM hubtrade.documentstatuses s
     WHERE s.Is_Base = 0 AND FIND_IN_SET(s.DocumentStatus_Id, v_ids) > 0;
    WHILE v_type IS NOT NULL DO
      CALL hubtrade.DocType__Changed(v_type);
      SELECT MIN(s.DocumentType_id) INTO v_type
        FROM hubtrade.documentstatuses s
       WHERE s.Is_Base = 0 AND FIND_IN_SET(s.DocumentStatus_Id, v_ids) > 0 AND s.DocumentType_id > v_type;
    END WHILE;

    DELETE IGNORE FROM hubtrade.documentstatuses
     WHERE Is_Base = 0
       AND DocumentStatus_Id IN (
             SELECT j.id FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j);
    COMMIT;
  END IF;

  SELECT s.DocumentStatus_Id
    FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = j.id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.DocStatus_SetTransitions;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocStatus_SetTransitions`(
  IN p_view_id    INT,
  IN p_from_id    INT,
  IN p_to_ids     LONGTEXT,     -- JSON-массив id статусов, например [12,14]
  IN p_system_ids LONGTEXT)     -- JSON-массив: какие из p_to_ids — системные переходы; NULL — нет
begin
-- =====================================================================
-- Заменяет все переходы из статуса p_from_id в форме типа или
-- представления p_view_id одной транзакцией.
--   * Статусы — основного типа (для представления — типа Base_Type_Id).
--   * Пустой массив (или NULL) — из статуса в этой форме переходов нет.
--   * Переход возможен только в другой статус того же типа.
--   * Утверждённый тип (представление) не меняется, проверка снимается
--     (DocType__Changed).
--   * p_system_ids — подмножество p_to_ids с Is_System = 1.
-- (MySql.Data не распознаёт JSON в параметрах процедур — текст.)
-- Результат: переходы из p_from_id в этой форме.
-- Используется: DocumentStatusRepository.SetTransitionsAsync
-- =====================================================================
  DECLARE v_main    INT;
  DECLARE v_type_id INT;
  DECLARE v_ids     LONGTEXT;
  DECLARE v_sys     LONGTEXT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  SET v_ids = COALESCE(NULLIF(TRIM(p_to_ids), ''), '[]');
  SET v_sys = COALESCE(NULLIF(TRIM(p_system_ids), ''), '[]');
  IF JSON_VALID(v_ids) = 0 OR JSON_VALID(v_sys) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Список статусов перехода задан неверно';
  END IF;
  IF JSON_TYPE(v_ids) <> 'ARRAY' OR JSON_TYPE(v_sys) <> 'ARRAY' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Список статусов перехода задан неверно';
  END IF;

  START TRANSACTION;
  SELECT IFNULL(Base_Type_Id, DocumentType_Id) INTO v_main
    FROM hubtrade.documenttypes WHERE DocumentType_Id = p_view_id;
  IF v_main IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Тип документа не найден';
  END IF;
  CALL hubtrade.DocType__Changed(p_view_id);
  SELECT DocumentType_id INTO v_type_id
    FROM hubtrade.documentstatuses WHERE DocumentStatus_Id = p_from_id FOR UPDATE;
  IF NOT (v_type_id <=> v_main) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Статус не относится к типу документа';
  END IF;

  IF EXISTS (SELECT 1
               FROM JSON_TABLE(v_ids, '$[*]' COLUMNS (id INT PATH '$')) j
               LEFT JOIN hubtrade.documentstatuses s
                      ON s.DocumentStatus_Id = j.id AND s.DocumentType_id = v_main
              WHERE s.DocumentStatus_Id IS NULL OR j.id = p_from_id) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Переход возможен только в другой статус того же типа документа';
  END IF;

  DELETE FROM hubtrade.documentstatus_transitions WHERE View_Type_Id = p_view_id AND FromStatus_Id = p_from_id;

  INSERT INTO hubtrade.documentstatus_transitions (View_Type_Id, FromStatus_Id, ToStatus_Id, Is_System)
  SELECT p_view_id, p_from_id, j.id,
         MAX(EXISTS (SELECT 1 FROM JSON_TABLE(v_sys, '$[*]' COLUMNS (id INT PATH '$')) k WHERE k.id = j.id))
    FROM JSON_TABLE(v_ids, '$[*]' COLUMNS (id INT PATH '$')) j
   GROUP BY j.id;
  COMMIT;

  SELECT Transition_Id, View_Type_Id, FromStatus_Id, ToStatus_Id, Is_System
    FROM hubtrade.documentstatus_transitions
   WHERE View_Type_Id = p_view_id AND FromStatus_Id = p_from_id
   ORDER BY ToStatus_Id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.DocStatus_Transfer;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocStatus_Transfer`(
  IN p_from_id    INT,         -- тип-источник
  IN p_to_ids     TEXT,        -- Id типов-получателей через запятую: '10,7'
  IN p_with_names TINYINT)     -- 1 — перенести и названия статусов
    MODIFIES SQL DATA
begin
-- =====================================================================
-- Перенос статусов и переходов типа документа в другие типы того же вида.
-- Одна транзакция: либо во все типы, либо ни в один.
--   * Базовые статусы сопоставляются по категории, дополнительные — по
--     категории и названию; недостающие создаются.
--   * Дополнительный статус получателя, которого нет в источнике,
--     удаляется. Если он стоит у документов или есть в истории, он
--     остаётся последним по порядку и без переходов.
--   * Порядок статусов — как в источнике.
--   * Переходы из формы получателя заменяются полностью, вместе с системными.
--   * Документы, их статусы и история не меняются. Переходы и названия
--     представлений (ордеров) получателя тоже: у них свои.
--   * Источник и получатель — не представление; утверждённый тип не
--     меняется, проверка получателя снимается (DocType__Changed).
-- Результат: строка на каждый получатель — DocumentType_Id,
-- DocumentType_Name, Created, Deleted, Kept (названия оставшихся лишних
-- статусов через запятую или NULL).
-- Зависит от: DocType__Changed
-- Используется: DocumentStatusRepository.TransferAsync
-- =====================================================================
  DECLARE v_ids     TEXT DEFAULT REPLACE(IFNULL(p_to_ids, ''), ' ', '');
  DECLARE v_found   INT DEFAULT 0;
  DECLARE v_kind    VARCHAR(20) DEFAULT NULL;
  DECLARE v_msg     VARCHAR(128) DEFAULT NULL;
  DECLARE v_type    INT;
  DECLARE v_max     INT;
  DECLARE v_created INT;
  DECLARE v_deleted INT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SET @ht_installer = NULL;
    RESIGNAL;
  END;

  IF v_ids NOT REGEXP '^[0-9]+(,[0-9]+)*$' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не выбраны типы, в которые переносятся статусы';
  END IF;

  START TRANSACTION;
  SELECT COUNT(*), MAX(t.Doc_Kind) INTO v_found, v_kind
    FROM hubtrade.documenttypes t
   WHERE t.DocumentType_Id = p_from_id AND t.Base_Type_Id IS NULL;
  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Тип-источник не найден или это представление без своих статусов';
  END IF;

  SELECT CONCAT('В тип «', LEFT(t.DocumentType_Name, 50), '» перенести нельзя: ',
                CASE WHEN t.DocumentType_Id = p_from_id THEN 'это источник'
                     WHEN t.Base_Type_Id IS NOT NULL THEN 'это представление'
                     ELSE 'другой вид документа' END) INTO v_msg
    FROM hubtrade.documenttypes t
   WHERE FIND_IN_SET(t.DocumentType_Id, v_ids) > 0
     AND (t.DocumentType_Id = p_from_id OR t.Base_Type_Id IS NOT NULL OR NOT (t.Doc_Kind <=> v_kind))
   ORDER BY t.DocumentType_Id
   LIMIT 1;
  IF v_msg IS NOT NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  DROP TEMPORARY TABLE IF EXISTS tmp_status_map, tmp_status_map_to, tmp_status_result;
  CREATE TEMPORARY TABLE tmp_status_map    (src_id INT PRIMARY KEY, dst_id INT NOT NULL);
  CREATE TEMPORARY TABLE tmp_status_map_to (src_id INT PRIMARY KEY, dst_id INT NOT NULL);
  CREATE TEMPORARY TABLE tmp_status_result (type_id INT PRIMARY KEY, created INT NOT NULL, deleted INT NOT NULL, kept TEXT);

  SELECT MIN(t.DocumentType_Id) INTO v_type
    FROM hubtrade.documenttypes t WHERE FIND_IN_SET(t.DocumentType_Id, v_ids) > 0;
  IF v_type IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Типы, в которые переносятся статусы, не найдены';
  END IF;

  WHILE v_type IS NOT NULL DO
    CALL hubtrade.DocType__Changed(v_type);

    DELETE FROM tmp_status_map;
    INSERT INTO tmp_status_map (src_id, dst_id)
    SELECT a.id, b.id
      FROM (SELECT s.DocumentStatus_Id AS id, s.DocumentStatus_Code AS code, s.Is_Base AS base,
                   IF(s.Is_Base = 1, '', s.DocumentStatus_Name) AS name,
                   ROW_NUMBER() OVER (PARTITION BY s.DocumentStatus_Code, s.Is_Base, IF(s.Is_Base = 1, '', s.DocumentStatus_Name)
                                      ORDER BY s.DocumentStatus_Order) AS rn
              FROM hubtrade.documentstatuses s WHERE s.DocumentType_id = p_from_id) a
      JOIN (SELECT s.DocumentStatus_Id AS id, s.DocumentStatus_Code AS code, s.Is_Base AS base,
                   IF(s.Is_Base = 1, '', s.DocumentStatus_Name) AS name,
                   ROW_NUMBER() OVER (PARTITION BY s.DocumentStatus_Code, s.Is_Base, IF(s.Is_Base = 1, '', s.DocumentStatus_Name)
                                      ORDER BY s.DocumentStatus_Order) AS rn
              FROM hubtrade.documentstatuses s WHERE s.DocumentType_id = v_type) b
        ON b.code = a.code AND b.base = a.base AND b.name = a.name AND b.rn = a.rn;

    -- лишние дополнительные статусы, которых нет ни у документов, ни в истории
    DELETE s FROM hubtrade.documentstatuses s
      LEFT JOIN tmp_status_map m ON m.dst_id = s.DocumentStatus_Id
     WHERE s.DocumentType_id = v_type AND s.Is_Base = 0 AND m.dst_id IS NULL
       AND NOT EXISTS (SELECT 1 FROM hubtrade.doc_registry r WHERE r.DocumentStatus_Id = s.DocumentStatus_Id)
       AND NOT EXISTS (SELECT 1 FROM hubtrade.document_status_history h
                        WHERE h.From_Status_Id = s.DocumentStatus_Id OR h.To_Status_Id = s.DocumentStatus_Id);
    SET v_deleted = ROW_COUNT();

    -- порядок уникален в типе: сначала все статусы сдвигаются, потом встают на места;
    -- триггер запрещает менять порядок — в обход
    SET @ht_installer = 1;
    UPDATE hubtrade.documentstatuses s
       SET s.DocumentStatus_Order = s.DocumentStatus_Order + 1000000
     WHERE s.DocumentType_id = v_type
     ORDER BY s.DocumentStatus_Order DESC;
    UPDATE hubtrade.documentstatuses s
      JOIN tmp_status_map m ON m.dst_id = s.DocumentStatus_Id
      JOIN hubtrade.documentstatuses f ON f.DocumentStatus_Id = m.src_id
       SET s.DocumentStatus_Order = f.DocumentStatus_Order;

    INSERT INTO hubtrade.documentstatuses
      (DocumentType_id, DocumentStatus_Code, Is_Base, DocumentStatus_Name, DocumentStatus_Short, DocumentStatus_Order)
    SELECT v_type, f.DocumentStatus_Code, f.Is_Base, f.DocumentStatus_Name, f.DocumentStatus_Short, f.DocumentStatus_Order
      FROM hubtrade.documentstatuses f
      LEFT JOIN tmp_status_map m ON m.src_id = f.DocumentStatus_Id
     WHERE f.DocumentType_id = p_from_id AND m.src_id IS NULL;
    SET v_created = ROW_COUNT();

    -- оставшиеся лишние — в конец
    SELECT MAX(f.DocumentStatus_Order) INTO v_max
      FROM hubtrade.documentstatuses f WHERE f.DocumentType_id = p_from_id;
    UPDATE hubtrade.documentstatuses s
      JOIN (SELECT k.DocumentStatus_Id AS id, ROW_NUMBER() OVER (ORDER BY k.DocumentStatus_Order) AS rn
              FROM hubtrade.documentstatuses k
             WHERE k.DocumentType_id = v_type AND k.DocumentStatus_Order >= 1000000) x ON x.id = s.DocumentStatus_Id
       SET s.DocumentStatus_Order = v_max + 10 * x.rn;
    SET @ht_installer = NULL;

    -- соответствие вместе с созданными
    DELETE FROM tmp_status_map;
    INSERT INTO tmp_status_map (src_id, dst_id)
    SELECT a.id, b.id
      FROM (SELECT s.DocumentStatus_Id AS id, s.DocumentStatus_Code AS code, s.Is_Base AS base,
                   IF(s.Is_Base = 1, '', s.DocumentStatus_Name) AS name,
                   ROW_NUMBER() OVER (PARTITION BY s.DocumentStatus_Code, s.Is_Base, IF(s.Is_Base = 1, '', s.DocumentStatus_Name)
                                      ORDER BY s.DocumentStatus_Order) AS rn
              FROM hubtrade.documentstatuses s WHERE s.DocumentType_id = p_from_id) a
      JOIN (SELECT s.DocumentStatus_Id AS id, s.DocumentStatus_Code AS code, s.Is_Base AS base,
                   IF(s.Is_Base = 1, '', s.DocumentStatus_Name) AS name,
                   ROW_NUMBER() OVER (PARTITION BY s.DocumentStatus_Code, s.Is_Base, IF(s.Is_Base = 1, '', s.DocumentStatus_Name)
                                      ORDER BY s.DocumentStatus_Order) AS rn
              FROM hubtrade.documentstatuses s WHERE s.DocumentType_id = v_type) b
        ON b.code = a.code AND b.base = a.base AND b.name = a.name AND b.rn = a.rn;
    DELETE FROM tmp_status_map_to;
    INSERT INTO tmp_status_map_to SELECT m.src_id, m.dst_id FROM tmp_status_map m;

    IF IFNULL(p_with_names, 0) <> 0 THEN
      UPDATE hubtrade.documentstatuses s
        JOIN tmp_status_map m ON m.dst_id = s.DocumentStatus_Id
        JOIN hubtrade.documentstatuses f ON f.DocumentStatus_Id = m.src_id
         SET s.DocumentStatus_Name  = f.DocumentStatus_Name,
             s.DocumentStatus_Short = f.DocumentStatus_Short;
    END IF;

    DELETE FROM hubtrade.documentstatus_transitions WHERE View_Type_Id = v_type;
    INSERT INTO hubtrade.documentstatus_transitions (View_Type_Id, FromStatus_Id, ToStatus_Id, Is_System)
    SELECT v_type, a.dst_id, b.dst_id, tr.Is_System
      FROM hubtrade.documentstatus_transitions tr
      JOIN tmp_status_map    a ON a.src_id = tr.FromStatus_Id
      JOIN tmp_status_map_to b ON b.src_id = tr.ToStatus_Id
     WHERE tr.View_Type_Id = p_from_id;

    INSERT INTO tmp_status_result (type_id, created, deleted, kept)
    SELECT v_type, v_created, v_deleted,
           (SELECT GROUP_CONCAT(s.DocumentStatus_Name ORDER BY s.DocumentStatus_Order SEPARATOR ', ')
              FROM hubtrade.documentstatuses s
              LEFT JOIN tmp_status_map m ON m.dst_id = s.DocumentStatus_Id
             WHERE s.DocumentType_id = v_type AND m.dst_id IS NULL);

    SELECT MIN(t.DocumentType_Id) INTO v_type
      FROM hubtrade.documenttypes t
     WHERE FIND_IN_SET(t.DocumentType_Id, v_ids) > 0 AND t.DocumentType_Id > v_type;
  END WHILE;
  COMMIT;

  SELECT r.type_id AS DocumentType_Id, t.DocumentType_Name, r.created AS Created, r.deleted AS Deleted, r.kept AS Kept
    FROM tmp_status_result r
    JOIN hubtrade.documenttypes t ON t.DocumentType_Id = r.type_id
   ORDER BY t.Parents;
  DROP TEMPORARY TABLE IF EXISTS tmp_status_map, tmp_status_map_to, tmp_status_result;
END$$
DELIMITER ;

-- Проверка: должно быть 10 и 3
SELECT (SELECT COUNT(*) FROM information_schema.ROUTINES
         WHERE ROUTINE_SCHEMA = 'hubtrade'
           AND ROUTINE_NAME IN ('DocType__Changed', 'DocType_SetState', 'DocType_Update', 'DocType_Move', 'DocType_Delete',
                                'DocStatus_Create', 'DocStatus_Update', 'DocStatus_Delete', 'DocStatus_SetTransitions',
                                'DocStatus_Transfer')) AS procedures_ready,
       (SELECT COUNT(*) FROM information_schema.COLUMNS
         WHERE TABLE_SCHEMA = 'hubtrade' AND TABLE_NAME = 'documenttypes'
           AND COLUMN_NAME IN ('Checked_UserId', 'Checked_By', 'Checked_Date')) AS columns_ready;
