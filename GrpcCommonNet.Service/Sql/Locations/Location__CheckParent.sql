CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Location__CheckParent`(
  IN p_id        INT,
  IN p_type      INT,
  IN p_parent_id INT)
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: проверяет, что место типа p_type может входить в p_parent_id.
--   0 — страна: только корень;
--   1 — регион, город, район: в страну или в другой город;
--   2 — склад и места глубже (ячейка, полка): в любое место.
-- p_id — перемещаемое место (NULL при создании): новый родитель не может
-- быть им самим или его потомком.
-- Используется: Location_Insert, Location_Update и процедуры совместимости
-- ---------------------------------------------------------------------
  DECLARE v_parent_type INT DEFAULT NULL;
  DECLARE v_parent_ids  VARCHAR(1000) DEFAULT NULL;

  IF p_type IS NULL OR p_type NOT IN (0, 1, 2) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неизвестный тип места расположения';
  END IF;

  IF p_parent_id IS NULL THEN
    IF p_type <> 0 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Город, район или склад должен входить в другое место расположения';
    END IF;
  ELSE
    IF p_type = 0 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Страна не может входить в другое место расположения';
    END IF;

    SELECT l.location_type, l.location_ids INTO v_parent_type, v_parent_ids
      FROM global_db.locations l
     WHERE l.location_id = p_parent_id;

    IF v_parent_type IS NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Родительское место расположения не найдено';
    END IF;
    IF p_type = 1 AND v_parent_type = 2 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Город или район не может входить в склад';
    END IF;
    IF p_id IS NOT NULL AND (p_parent_id = p_id OR FIND_IN_SET(p_id, v_parent_ids) > 0) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Место расположения нельзя перенести в само себя или в своего потомка';
    END IF;
  END IF;
END
