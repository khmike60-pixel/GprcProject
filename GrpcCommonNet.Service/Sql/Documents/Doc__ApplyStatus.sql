CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Doc__ApplyStatus`(
  IN p_doc_id    INT,
  IN p_view_id   INT,          -- тип или представление, из формы которого переход; 0/NULL — тип документа
  IN p_to_status INT,
  IN p_date      DATETIME,     -- NULL — сейчас
  IN p_reason    TEXT,
  IN p_is_system TINYINT,
  IN p_user_id   INT,
  IN p_user_by   VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Служебная: один переход статуса без обработчика вида документа.
--   * Представление — сам тип или представление (Base_Type_Id) типа.
--   * Новый статус — статус типа документа, не текущий.
--   * Переход должен быть в documentstatus_transitions для представления;
--     системный (Is_System = 1) — только при p_is_system = 1.
--   * Дата: не позже текущего момента и не раньше даты текущего статуса.
--     У категории DRAFT дата всегда равна дате документа, p_date не
--     учитывается и эти проверки не действуют.
--   * Категория REJECTED от пользователя — причина обязательна.
--   * Пишет статус в реестр и строку истории. Своей транзакции нет.
-- Используется: Doc_SetStatus, обработчики (WhDoc__OnStatus)
-- ---------------------------------------------------------------------
  DECLARE v_type      INT;
  DECLARE v_view      INT;
  DECLARE v_view_base INT;
  DECLARE v_from      INT;
  DECLARE v_from_date DATETIME;
  DECLARE v_from_code VARCHAR(30);
  DECLARE v_to_code   VARCHAR(30);
  DECLARE v_doc_date  DATE;
  DECLARE v_date      DATETIME DEFAULT IFNULL(p_date, NOW());
  DECLARE v_msg       VARCHAR(255);

  SELECT r.DocumentType_Id, r.DocumentStatus_Id, r.Status_Date, r.Doc_Date, s.DocumentStatus_Code
    INTO v_type, v_from, v_from_date, v_doc_date, v_from_code
    FROM hubtrade.doc_registry r
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
   WHERE r.Doc_Id = p_doc_id
     FOR UPDATE;
  IF v_type IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;

  SET v_view = IFNULL(NULLIF(p_view_id, 0), v_type);
  IF v_view <> v_type THEN
    SELECT t.Base_Type_Id INTO v_view_base FROM hubtrade.documenttypes t WHERE t.DocumentType_Id = v_view;
    IF NOT (v_view_base <=> v_type) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Представление не относится к типу документа';
    END IF;
  END IF;

  SELECT s.DocumentStatus_Code INTO v_to_code
    FROM hubtrade.documentstatuses s
   WHERE s.DocumentStatus_Id = p_to_status AND s.DocumentType_id = v_type;
  IF v_to_code IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Статус не относится к типу документа';
  END IF;

  IF p_to_status = v_from THEN
    SET v_msg = LEFT(CONCAT('Документ уже в статусе «', hubtrade.Doc__StatusName(v_view, p_to_status), '»'), 255);
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  IF NOT EXISTS (SELECT 1 FROM hubtrade.documentstatus_transitions x
                  WHERE x.View_Type_Id = v_view
                    AND x.FromStatus_Id = v_from
                    AND x.ToStatus_Id = p_to_status
                    AND (x.Is_System = 0 OR p_is_system = 1)) THEN
    SET v_msg = LEFT(CONCAT('Переход из статуса «', hubtrade.Doc__StatusName(v_view, v_from), '» в «',
                            hubtrade.Doc__StatusName(v_view, p_to_status), '» не разрешён'), 255);
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  IF v_to_code = 'DRAFT' THEN
    SET v_date = v_doc_date;
  ELSEIF v_date > NOW() THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Дата статуса позже текущего момента';
  ELSEIF v_date < v_from_date THEN
    SET v_msg = IF(v_from_code = 'DRAFT',
                   CONCAT('Дата статуса раньше даты документа (', DATE_FORMAT(v_from_date, '%d.%m.%Y'), ')'),
                   CONCAT('Дата статуса раньше даты текущего статуса (', DATE_FORMAT(v_from_date, '%d.%m.%Y %H:%i'), ')'));
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;
  IF v_to_code = 'REJECTED' AND IFNULL(p_is_system, 0) = 0 AND IFNULL(TRIM(p_reason), '') = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Укажите причину отклонения';
  END IF;

  UPDATE hubtrade.doc_registry r
     SET r.DocumentStatus_Id = p_to_status,
         r.Status_Date       = v_date,
         r.update_at         = NOW(),
         r.update_by         = p_user_by,
         r.update_userid     = NULLIF(p_user_id, 0)
   WHERE r.Doc_Id = p_doc_id;

  INSERT INTO hubtrade.document_status_history
         (Doc_Id, View_Type_Id, From_Status_Id, To_Status_Id, Status_Date, Reason, Is_System,
          create_at, create_by, create_userid)
  VALUES (p_doc_id, v_view, v_from, p_to_status, v_date, NULLIF(TRIM(p_reason), ''), IFNULL(p_is_system, 0),
          NOW(), p_user_by, NULLIF(p_user_id, 0));
END