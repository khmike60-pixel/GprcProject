CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Doc_SetStatus`(
  IN p_doc_id          INT,
  IN p_view_id         INT,
  IN p_expected_status INT,
  IN p_to_status       INT,
  IN p_date            DATETIME,
  IN p_reason          TEXT,
  IN p_user_id         INT,
  IN p_user_by         VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Смена статуса любого документа пользователем (одна операция — один
-- переход).
--   p_view_id         — тип или представление, из формы которого меняется
--                       статус; 0/NULL — тип документа.
--   p_expected_status — статус, который видел пользователь; на сервере
--                       другой — ошибка, ничего не пишется.
--   Проверки и запись — Doc__ApplyStatus; затем обработчик вида
--   документа (Doc__OnStatus): ордера, перемещения и т.п.
--   Своей транзакции нет: вызывается в транзакции репозитория.
-- Используется: WhDocumentRepository.SetStatusAsync, ContractRepository.SetStatusAsync
-- ---------------------------------------------------------------------
  DECLARE v_from INT;
  DECLARE v_date DATETIME;

  SELECT r.DocumentStatus_Id INTO v_from FROM hubtrade.doc_registry r WHERE r.Doc_Id = p_doc_id FOR UPDATE;
  IF v_from IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;
  IF NOT (v_from <=> p_expected_status) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Статус документа изменён другим пользователем. Обновите данные';
  END IF;

  CALL hubtrade.Doc__ApplyStatus(p_doc_id, p_view_id, p_to_status, p_date, p_reason, 0, p_user_id, p_user_by);

  SELECT r.Status_Date INTO v_date FROM hubtrade.doc_registry r WHERE r.Doc_Id = p_doc_id;
  CALL hubtrade.Doc__OnStatus(p_doc_id, v_from, p_to_status, v_date, p_reason, 0, p_user_id, p_user_by);
END