CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Contragent_Delete`(
  IN p_id INT)
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Удаление контрагента вместе с его данными: юрлицо, физлицо, подписанты,
-- семья, типы.
--   * Используемый контрагент не удаляется: ошибка с перечнем, где он
--     используется (Contragent_GetUsage).
--   * Своей транзакции нет: её открывает сервер.
-- Используется: ContragentRepository.DeleteAsync
-- ---------------------------------------------------------------------
  DECLARE v_name  VARCHAR(30);
  DECLARE v_found INT DEFAULT 0;
  DECLARE v_usage VARCHAR(1000);
  DECLARE v_msg   VARCHAR(1500);

  SELECT 1, s.MCODE_SUBJ INTO v_found, v_name FROM global_db.m_subject s WHERE s.ID_M_SUBJ = p_id FOR UPDATE;
  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Контрагент не найден';
  END IF;

  CALL global_db.Contragent_GetUsage(p_id, v_usage);
  IF v_usage IS NOT NULL THEN
    -- Текст ошибки MySQL — не длиннее 128 знаков
    SET v_msg = CONCAT('Используется: ', v_usage);
    IF CHAR_LENGTH(v_msg) > 128 THEN
      SET v_msg = CONCAT(LEFT(v_msg, 127), '…');
    END IF;
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  DELETE FROM global_db.m_subject_and_types_rel WHERE ID_M_SUBJ = p_id;
  DELETE FROM global_db.m_family         WHERE ID_M_SUBJ = p_id;
  DELETE FROM global_db.m_entity_signing WHERE ID_M_SUBJ = p_id;
  DELETE FROM global_db.m_entity         WHERE ID_M_SUBJ = p_id;
  DELETE FROM global_db.m_person         WHERE ID_M_SUBJ = p_id;
  DELETE FROM global_db.m_subject        WHERE ID_M_SUBJ = p_id;
END
