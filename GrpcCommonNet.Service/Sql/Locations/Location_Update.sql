CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Location_Update`(
  IN p_id              INT,           -- изменяемое место
  IN p_target_parentId INT,           -- новый родитель; NULL или 0 — не менять
  IN p_new_name        VARCHAR(250),  -- новое наименование; пусто — не менять
  IN p_data            TEXT,          -- новые данные JSON; пусто — не менять
  IN p_new_code        VARCHAR(10))   -- новое краткое обозначение; пусто — не менять
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Изменение места расположения в global_db.locations.
--   * Тип места не меняется. Новый родитель проверяется по типу и на
--     зацикливание; место хранения остаётся в своём складе
--     (Location__CheckParent).
--   * Наименование и краткое обозначение склада и места хранения
--     проверяются с учётом нового родителя (Location__CheckNameCode).
--   * Пути пересчитываются у места и всех его потомков.
-- Результат: изменённая строка locations.
-- Используется: LocationRepository.UpdateAsync
-- ---------------------------------------------------------------------
  DECLARE v_type   INT DEFAULT NULL;
  DECLARE v_parent INT DEFAULT NULLIF(p_target_parentId, 0);
  DECLARE v_name   VARCHAR(250);
  DECLARE v_code   VARCHAR(10);

  SELECT l.location_type,
         IFNULL(v_parent, l.location_ParentId),
         IF(TRIM(IFNULL(p_new_name, '')) = '', l.location_name, TRIM(p_new_name)),
         IF(TRIM(IFNULL(p_new_code, '')) = '', l.location_code, p_new_code)
    INTO v_type, v_parent, v_name, v_code
    FROM global_db.locations l
   WHERE l.location_id = p_id;

  IF v_type IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Место расположения не найдено';
  END IF;

  IF NULLIF(p_target_parentId, 0) IS NOT NULL THEN
    CALL global_db.Location__CheckParent(p_id, v_type, v_parent);
  END IF;
  CALL global_db.Location__CheckNameCode(p_id, v_type, v_parent, v_name, v_code);

  UPDATE global_db.locations l
     SET l.location_ParentId = v_parent,
         l.location_name = v_name,
         l.location_code = v_code,
         l.location_data = IF(TRIM(IFNULL(p_data, '')) = '', l.location_data, CAST(p_data AS JSON))
   WHERE l.location_id = p_id;

  CALL global_db.Location__RebuildPaths(p_id);

  SELECT * FROM global_db.locations WHERE location_id = p_id;
END
