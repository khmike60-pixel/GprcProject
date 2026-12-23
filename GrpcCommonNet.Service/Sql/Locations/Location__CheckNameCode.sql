CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Location__CheckNameCode`(
  IN    p_id        INT,            -- изменяемое место; NULL — создаётся новое
  IN    p_type      INT,            -- тип места
  IN    p_parent_id INT,            -- родитель (новый или текущий)
  IN    p_name      VARCHAR(250),   -- наименование (уже без пробелов по краям)
  INOUT p_code      VARCHAR(10))    -- краткое обозначение; возвращается приведённым
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: проверка наименования и краткого обозначения (КО) склада
-- и места хранения.
--   * КО: 1–2 символа, латинские буквы и цифры; приводится к верхнему
--     регистру. Обязательно для складов (2) и мест хранения (3);
--     у стран и городов КО нет (NULL).
--   * Наименование — уникально среди складов и мест одного родителя.
--   * КО склада — уникально среди всех складов;
--     КО места хранения — уникально у одного родителя.
-- Используется: Location_Insert, Location_Update
-- ---------------------------------------------------------------------
  DECLARE v_msg VARCHAR(500);

  IF p_type < 2 THEN
    SET p_code = NULL;
  ELSE
    SET p_code = UPPER(TRIM(IFNULL(p_code, '')));

    IF p_code = '' THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указано краткое обозначение склада или места хранения';
    END IF;
    IF NOT REGEXP_LIKE(p_code, '^[A-Z0-9]{1,2}$', 'c') THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Краткое обозначение — 1 или 2 символа: латинские буквы и цифры';
    END IF;

    IF EXISTS (SELECT 1 FROM global_db.locations l
                WHERE l.location_ParentId = p_parent_id
                  AND l.location_type >= 2
                  AND l.location_name = p_name
                  AND l.location_id <> IFNULL(p_id, 0)) THEN
      SET v_msg = CONCAT('Наименование «', p_name, '» уже есть у этого родителя');
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;

    IF p_type = 2 THEN
      SELECT CONCAT('Краткое обозначение «', p_code, '» уже есть у склада «', l.location_name, '»') INTO v_msg
        FROM global_db.locations l
       WHERE l.location_type = 2
         AND l.location_code = p_code
         AND l.location_id <> IFNULL(p_id, 0)
       LIMIT 1;
    ELSE
      SELECT CONCAT('Краткое обозначение «', p_code, '» уже есть у места «', l.location_name, '»') INTO v_msg
        FROM global_db.locations l
       WHERE l.location_ParentId = p_parent_id
         AND l.location_type = 3
         AND l.location_code = p_code
         AND l.location_id <> IFNULL(p_id, 0)
       LIMIT 1;
    END IF;
    IF v_msg IS NOT NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;
  END IF;
END
