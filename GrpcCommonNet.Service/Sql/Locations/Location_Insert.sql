CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Location_Insert`(
  IN p_parent_id INT,           -- родитель; NULL или 0 — корень (только для страны)
  IN p_name      VARCHAR(250),  -- наименование
  IN p_type      INT,           -- 0 страна, 1 регион/город/район, 2 склад, 3 место хранения
  IN p_data      TEXT,          -- дополнительные данные JSON (коды, телефон); NULL — {}
  IN p_code      VARCHAR(10))   -- краткое обозначение склада или места хранения (1–2 символа)
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Создание места расположения в global_db.locations.
--   * Тип проверяется по родителю (Location__CheckParent).
--   * Наименование и краткое обозначение склада и места хранения
--     проверяются на формат и уникальность (Location__CheckNameCode).
--   * Пути location_ids / location_names / location_codes строятся по родителю.
-- Результат: созданная строка locations.
-- Используется: LocationRepository.CreateAsync
-- ---------------------------------------------------------------------
  DECLARE v_parent INT DEFAULT NULLIF(p_parent_id, 0);
  DECLARE v_name   VARCHAR(250) DEFAULT TRIM(IFNULL(p_name, ''));
  DECLARE v_code   VARCHAR(10) DEFAULT p_code;
  DECLARE v_id     INT;

  IF v_name = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указано наименование места расположения';
  END IF;

  CALL global_db.Location__CheckParent(NULL, p_type, v_parent);
  CALL global_db.Location__CheckNameCode(NULL, p_type, v_parent, v_name, v_code);

  INSERT INTO global_db.locations (location_ParentId, location_name, location_code, location_type, location_data)
  VALUES (v_parent, v_name, v_code, p_type, IF(TRIM(IFNULL(p_data, '')) = '', JSON_OBJECT(), CAST(p_data AS JSON)));

  SET v_id = LAST_INSERT_ID();
  CALL global_db.Location__RebuildPaths(v_id);

  SELECT * FROM global_db.locations WHERE location_id = v_id;
END
