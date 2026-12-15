CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Location_Update`(
  IN p_id              INT,           -- изменяемое место
  IN p_target_parentId INT,           -- новый родитель; NULL или 0 — не менять
  IN p_new_name        VARCHAR(250),  -- новое наименование; пусто — не менять
  IN p_data            TEXT)          -- новые данные JSON; пусто — не менять
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Изменение места расположения в global_db.locations.
--   * Тип места не меняется. Новый родитель проверяется по типу и на
--     зацикливание (Location__CheckParent).
--   * Пути пересчитываются у места и всех его потомков.
-- Результат: изменённая строка locations.
-- Используется: LocationRepository.UpdateAsync
-- ---------------------------------------------------------------------
  DECLARE v_type   INT DEFAULT NULL;
  DECLARE v_parent INT DEFAULT NULLIF(p_target_parentId, 0);

  SELECT l.location_type INTO v_type
    FROM global_db.locations l
   WHERE l.location_id = p_id;

  IF v_type IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Место расположения не найдено';
  END IF;

  IF v_parent IS NOT NULL THEN
    CALL global_db.Location__CheckParent(p_id, v_type, v_parent);
  END IF;

  UPDATE global_db.locations l
     SET l.location_ParentId = IFNULL(v_parent, l.location_ParentId),
         l.location_name = IF(TRIM(IFNULL(p_new_name, '')) = '', l.location_name, TRIM(p_new_name)),
         l.location_data = IF(TRIM(IFNULL(p_data, '')) = '', l.location_data, CAST(p_data AS JSON))
   WHERE l.location_id = p_id;

  CALL global_db.Location__RebuildPaths(p_id);

  SELECT * FROM global_db.locations WHERE location_id = p_id;
END
