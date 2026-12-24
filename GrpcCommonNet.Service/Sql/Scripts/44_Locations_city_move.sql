-- 44. Регионы и города: в город или район, в котором есть склады, нельзя
--     добавить или перенести другой город или район (город со складами
--     не может быть регионом). Перенос города в регион — Location_Update
--     с новым родителем (форма «Страны, регионы и города», «Перенести»).
--     Меняется только Location__CheckParent. Триггеры не меняются.

DROP PROCEDURE IF EXISTS global_db.Location__CheckParent;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Location__CheckParent`(
  IN p_id        INT,
  IN p_type      INT,
  IN p_parent_id INT)
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: проверяет, что место типа p_type может входить в p_parent_id.
--   0 — страна: только корень;
--   1 — регион, город, район: в страну или в другой город, в котором
--       нет складов (город со складами не может быть регионом);
--   2 — склад: только в город или район;
--   3 — место хранения (комната, стеллаж, полка): в склад или в другое место.
-- p_id — перемещаемое место (NULL при создании): новый родитель не может
-- быть им самим или его потомком; место хранения нельзя перенести
-- в другой склад (это перемещение товара — только документом).
-- Используется: Location_Insert, Location_Update и процедуры совместимости
-- ---------------------------------------------------------------------
  DECLARE v_parent_type INT DEFAULT NULL;
  DECLARE v_parent_ids  VARCHAR(1000) DEFAULT NULL;
  DECLARE v_ids         VARCHAR(1000) DEFAULT NULL;
  DECLARE v_parent_name VARCHAR(250)  DEFAULT NULL;
  DECLARE v_msg         VARCHAR(500)  DEFAULT NULL;

  IF p_type IS NULL OR p_type NOT IN (0, 1, 2, 3) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неизвестный тип места расположения';
  END IF;

  IF p_parent_id IS NULL THEN
    IF p_type <> 0 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Город, склад или место хранения должны входить в другое место расположения';
    END IF;
  ELSE
    IF p_type = 0 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Страна не может входить в другое место расположения';
    END IF;

    SELECT l.location_type, l.location_ids, l.location_name INTO v_parent_type, v_parent_ids, v_parent_name
      FROM global_db.locations l
     WHERE l.location_id = p_parent_id;

    IF v_parent_type IS NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Родительское место расположения не найдено';
    END IF;
    IF p_type = 1 AND v_parent_type NOT IN (0, 1) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Город или район может входить только в страну или в другой город';
    END IF;
    IF p_type = 1 AND v_parent_type = 1
       AND EXISTS (SELECT 1 FROM global_db.locations w
                    WHERE w.location_ParentId = p_parent_id
                      AND w.location_type = 2) THEN
      SET v_msg = CONCAT('В «', v_parent_name, '» есть склады — добавить или перенести в него город или район нельзя');
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;
    IF p_type = 2 AND v_parent_type <> 1 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Склад может входить только в город или район';
    END IF;
    IF p_type = 3 AND v_parent_type NOT IN (2, 3) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Место хранения может входить только в склад или в другое место хранения';
    END IF;

    IF p_id IS NOT NULL THEN
      IF p_parent_id = p_id OR FIND_IN_SET(p_id, v_parent_ids) > 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Место расположения нельзя перенести в само себя или в своего потомка';
      END IF;

      -- Место хранения остаётся в своём складе
      IF p_type = 3 THEN
        SELECT l.location_ids INTO v_ids FROM global_db.locations l WHERE l.location_id = p_id;
        IF global_db.Location__WarehouseId(v_ids) <> global_db.Location__WarehouseId(v_parent_ids) THEN
          SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Место хранения нельзя перенести в другой склад';
        END IF;
      END IF;
    END IF;
  END IF;
END$$
DELIMITER ;
