CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`UpdatePlacesForeignKeys`(IN _Old_Place_ParentId int, IN _Old_Place_Id int)
BEGIN
-- Совместимость: places заменена на locations. Во всех таблицах со ссылкой
-- на locations заменяет _Old_Place_Id на _Old_Place_ParentId (NULL — ссылка снимается).
-- Каждый UPDATE выполняется отдельно.
  DECLARE v_sql  VARCHAR(2000);
  DECLARE v_done INT DEFAULT FALSE;
  DECLARE cur CURSOR FOR
    SELECT CONCAT('UPDATE `', k.TABLE_SCHEMA, '`.`', k.TABLE_NAME, '` SET `', k.COLUMN_NAME, '` = ',
                  IFNULL(_Old_Place_ParentId, 'NULL'), ' WHERE `', k.COLUMN_NAME, '` = ', _Old_Place_Id)
      FROM information_schema.KEY_COLUMN_USAGE k
     WHERE k.REFERENCED_TABLE_SCHEMA = 'global_db'
       AND k.REFERENCED_TABLE_NAME = 'locations'
       AND k.REFERENCED_COLUMN_NAME = 'location_id'
       AND NOT (k.TABLE_SCHEMA = 'global_db' AND k.TABLE_NAME = 'locations');
  DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = TRUE;

  IF _Old_Place_Id IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указано место расположения';
  END IF;

  OPEN cur;
  read_loop: LOOP
    FETCH cur INTO v_sql;
    IF v_done THEN
      LEAVE read_loop;
    END IF;
    SET @ht_loc_sql = v_sql;
    PREPARE stmt FROM @ht_loc_sql;
    EXECUTE stmt;
    DEALLOCATE PREPARE stmt;
  END LOOP;
  CLOSE cur;
END
