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
END
