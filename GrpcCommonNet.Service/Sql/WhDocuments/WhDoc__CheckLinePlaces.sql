CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDoc__CheckLinePlaces`(
  IN p_document_id   INT,
  IN p_place_from_id INT,      -- место отбора; NULL — не проверяется
  IN p_place_to_id   INT)      -- место приёмки; NULL — не проверяется
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: проверка мест хранения строки складского документа.
--   * Место отбора — место хранения (тип 3) склада-отправителя документа
--     (LocationFrom_Id), место приёмки — склада-получателя (LocationTo_Id)
--     или сам этот склад (в ордерах приёма подставляется, если место не
--     указано).
-- Используется: WhDocLine_Create, WhDocLine_Update
-- ---------------------------------------------------------------------
  DECLARE v_loc_from INT;
  DECLARE v_loc_to   INT;
  DECLARE v_type     INT;
  DECLARE v_ids      VARCHAR(1000);
  DECLARE v_name     VARCHAR(250);
  DECLARE v_msg      VARCHAR(500);

  IF p_place_from_id IS NULL AND p_place_to_id IS NULL THEN
    -- проверять нечего
    SET v_msg = NULL;
  ELSE
    SELECT r.LocationFrom_Id, r.LocationTo_Id INTO v_loc_from, v_loc_to
      FROM hubtrade.doc_registry r
     WHERE r.Doc_Id = p_document_id;

    IF p_place_from_id IS NOT NULL THEN
      SET v_type = NULL;
      SELECT l.location_type, l.location_ids, l.location_name INTO v_type, v_ids, v_name
        FROM global_db.locations l
       WHERE l.location_id = p_place_from_id;

      IF v_type IS NULL OR v_type <> 3 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Место отбора должно быть местом хранения склада';
      END IF;
      IF v_loc_from IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Место отбора указать нельзя: в документе не указан склад отправителя';
      END IF;
      IF NOT (global_db.Location__WarehouseId(v_ids) <=> v_loc_from) THEN
        SET v_msg = CONCAT('Место «', v_name, '» не относится к складу отправителя');
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
      END IF;
    END IF;

    IF p_place_to_id IS NOT NULL AND NOT (p_place_to_id <=> v_loc_to) THEN
      SET v_type = NULL;
      SELECT l.location_type, l.location_ids, l.location_name INTO v_type, v_ids, v_name
        FROM global_db.locations l
       WHERE l.location_id = p_place_to_id;

      IF v_type IS NULL OR v_type <> 3 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Место приёмки должно быть местом хранения склада';
      END IF;
      IF v_loc_to IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Место приёмки указать нельзя: в документе не указан склад получателя';
      END IF;
      IF NOT (global_db.Location__WarehouseId(v_ids) <=> v_loc_to) THEN
        SET v_msg = CONCAT('Место «', v_name, '» не относится к складу получателя');
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
      END IF;
    END IF;
  END IF;
END