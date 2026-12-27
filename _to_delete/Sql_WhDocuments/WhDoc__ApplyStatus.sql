CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDoc__ApplyStatus`(
  IN p_id        INT,
  IN p_view_id   INT,
  IN p_to_code   VARCHAR(30),
  IN p_date      DATETIME,
  IN p_reason    TEXT,
  IN p_is_system TINYINT,
  IN p_user_id   INT,
  IN p_user_by   VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Служебная: один переход статуса складского документа, без синхронизации.
--   p_view_id — представление (тип документа или его ордер-представление);
--     0/NULL — тип документа.
--   * Переход должен быть в documenttype_transitions представления;
--     системный (Is_System = 1) — только при p_is_system = 1.
--   * Дата: NULL — сейчас; не позже текущего момента и не раньше даты
--     текущего статуса.
--   * REJECTED от пользователя — причина обязательна.
--   * Пишет статус в документ и строку истории.
--   * Своей транзакции нет.
-- Используется: WhDoc_SetStatus
-- ---------------------------------------------------------------------
  DECLARE v_type_id   INT;
  DECLARE v_view_id   INT;
  DECLARE v_view_base INT;
  DECLARE v_from      VARCHAR(30);
  DECLARE v_from_date DATETIME;
  DECLARE v_date      DATETIME DEFAULT IFNULL(p_date, NOW());
  DECLARE v_from_name VARCHAR(100);
  DECLARE v_to_name   VARCHAR(100);
  DECLARE v_msg       VARCHAR(255);

  SELECT d.DocumentType_Id, d.Status_Code, d.Status_Date INTO v_type_id, v_from, v_from_date
    FROM hubtrade.wh_documents d
   WHERE d.WhDocument_Id = p_id
     FOR UPDATE;

  IF v_type_id IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;

  SET v_view_id = IFNULL(NULLIF(p_view_id, 0), v_type_id);
  IF v_view_id <> v_type_id THEN
    SELECT t.Base_Type_Id INTO v_view_base
      FROM hubtrade.documenttypes t WHERE t.DocumentType_Id = v_view_id;
    IF NOT (v_view_base <=> v_type_id) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Представление не относится к типу документа';
    END IF;
  END IF;

  SELECT IFNULL(n.Status_Name, b.DocumentStatus_Name) INTO v_to_name
    FROM hubtrade.documentstatus_base b
    LEFT JOIN hubtrade.documenttype_status_names n
      ON n.DocumentType_Id = v_view_id AND n.Status_Code = b.DocumentStatus_Code
   WHERE b.DocumentStatus_Code = p_to_code;

  IF v_to_name IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неизвестный статус';
  END IF;

  IF p_to_code = v_from THEN
    SET v_msg = CONCAT('Документ уже в статусе «', v_to_name, '»');
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  IF NOT EXISTS (SELECT 1 FROM hubtrade.documenttype_transitions x
                  WHERE x.DocumentType_Id = v_view_id
                    AND x.From_Code = v_from
                    AND x.To_Code = p_to_code
                    AND (x.Is_System = 0 OR p_is_system = 1)) THEN
    SELECT IFNULL(n.Status_Name, b.DocumentStatus_Name) INTO v_from_name
      FROM hubtrade.documentstatus_base b
      LEFT JOIN hubtrade.documenttype_status_names n
        ON n.DocumentType_Id = v_view_id AND n.Status_Code = b.DocumentStatus_Code
     WHERE b.DocumentStatus_Code = v_from;
    SET v_msg = CONCAT('Переход из статуса «', IFNULL(v_from_name, v_from), '» в «', v_to_name, '» не разрешён');
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  IF v_date > NOW() THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Дата статуса позже текущего момента';
  END IF;
  IF v_date < v_from_date THEN
    SET v_msg = CONCAT('Дата статуса раньше даты текущего статуса (', DATE_FORMAT(v_from_date, '%d.%m.%Y %H:%i'), ')');
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;
  IF p_to_code = 'REJECTED' AND p_is_system = 0 AND IFNULL(TRIM(p_reason), '') = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Укажите причину отклонения';
  END IF;

  UPDATE hubtrade.wh_documents d
     SET d.Status_Code   = p_to_code,
         d.Status_Date   = v_date,
         d.update_at     = NOW(),
         d.update_by     = p_user_by,
         d.update_userid = NULLIF(p_user_id, 0)
   WHERE d.WhDocument_Id = p_id;

  INSERT INTO hubtrade.whdocument_status_history
         (WhDocument_Id, View_Type_Id, From_Code, To_Code, Status_Date, Reason, Is_System,
          create_at, create_by, create_userid)
  VALUES (p_id, v_view_id, v_from, p_to_code, v_date, NULLIF(TRIM(p_reason), ''), IFNULL(p_is_system, 0),
          NOW(), p_user_by, NULLIF(p_user_id, 0));
END
