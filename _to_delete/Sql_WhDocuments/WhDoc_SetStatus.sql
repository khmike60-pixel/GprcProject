CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDoc_SetStatus`(
  IN p_id            INT,
  IN p_view_id       INT,
  IN p_expected_code VARCHAR(30),
  IN p_to_code       VARCHAR(30),
  IN p_date          DATETIME,
  IN p_reason        TEXT,
  IN p_user_id       INT,
  IN p_user_by       VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Перевод складского документа в другой статус пользователем
-- (одна операция — один переход).
--   p_view_id       — представление, из формы которого меняется статус.
--   p_expected_code — статус, который видел пользователь; на сервере
--                     другой — ошибка, ничего не пишется.
--   Проверки и запись — WhDoc__ApplyStatus. Затем перемещение:
--   * «Отгрузка на другой склад» → CONFIRMED: создаётся «Прием с другого
--     склада» в CONFIRMED (WhDoc__CreateTransferIn);
--   * «Отгрузка на другой склад» из CONFIRMED → DRAFT / CANCELLED:
--     ожидающая приемка → CANCELLED (системой);
--   * «Прием с другого склада» → EXECUTED / REJECTED: отгрузка-основание
--     → тот же статус (системой, с той же датой и причиной).
--   * Своей транзакции нет: вызывается в транзакции репозитория.
-- Используется: WhDocumentRepository.SetStatusAsync
-- ---------------------------------------------------------------------
  DECLARE v_code      VARCHAR(30);
  DECLARE v_type_code VARCHAR(100);
  DECLARE v_basis_id  INT;
  DECLARE v_date      DATETIME;
  DECLARE v_in_id     INT;
  DECLARE v_in_type   INT;

  SELECT d.Status_Code, t.DocumentType_Code, d.Basis_Id INTO v_code, v_type_code, v_basis_id
    FROM hubtrade.wh_documents d
    JOIN hubtrade.documenttypes t ON t.DocumentType_Id = d.DocumentType_Id
   WHERE d.WhDocument_Id = p_id
     FOR UPDATE;

  IF v_code IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;
  IF NOT (v_code <=> p_expected_code) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Статус документа изменён другим пользователем. Обновите данные';
  END IF;

  CALL hubtrade.WhDoc__ApplyStatus(p_id, p_view_id, p_to_code, p_date, p_reason, 0, p_user_id, p_user_by);

  SELECT d.Status_Date INTO v_date FROM hubtrade.wh_documents d WHERE d.WhDocument_Id = p_id;

  IF v_type_code = 'Order_TransferOut' THEN
    IF p_to_code = 'CONFIRMED' THEN
      CALL hubtrade.WhDoc__CreateTransferIn(p_id, v_date, p_user_id, p_user_by, v_in_id);
    ELSEIF v_code = 'CONFIRMED' AND p_to_code IN ('DRAFT', 'CANCELLED') THEN
      SELECT t.DocumentType_Id INTO v_in_type
        FROM hubtrade.documenttypes t WHERE t.DocumentType_Code = 'Order_TransferIn';
      SELECT MIN(d.WhDocument_Id) INTO v_in_id
        FROM hubtrade.wh_documents d
       WHERE d.Basis_Id = p_id AND d.DocumentType_Id = v_in_type AND d.Status_Code = 'CONFIRMED';
      IF v_in_id IS NOT NULL THEN
        CALL hubtrade.WhDoc__ApplyStatus(v_in_id, v_in_type, 'CANCELLED', v_date, NULL, 1, p_user_id, p_user_by);
      END IF;
    END IF;
  ELSEIF v_type_code = 'Order_TransferIn' AND p_to_code IN ('EXECUTED', 'REJECTED') AND v_basis_id IS NOT NULL THEN
    CALL hubtrade.WhDoc__ApplyStatus(v_basis_id, NULL, p_to_code, v_date, p_reason, 1, p_user_id, p_user_by);
  END IF;
END
