DROP PROCEDURE IF EXISTS hubtrade.Global_AddNewRole;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Global_AddNewRole`(
  IN _Name VARCHAR(100))      -- наименование; пусто — «Новая роль N»
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Новая роль без прав. Возвращает её запись.
-- Используется: PermissionRepository.AddRoleAsync
-- ---------------------------------------------------------------------
  DECLARE v_name VARCHAR(100) DEFAULT NULLIF(TRIM(_Name), '');
  DECLARE v_number INT DEFAULT 1;

  IF v_name IS NULL THEN
    SET v_name = 'Новая роль 1';
    WHILE EXISTS (SELECT 1 FROM global_db.roles r WHERE r.Role_Name = v_name) DO
      SET v_number = v_number + 1;
      SET v_name = CONCAT('Новая роль ', v_number);
    END WHILE;
  END IF;

  INSERT INTO global_db.roles (Role_Name) VALUES (v_name);

  SELECT r.* FROM global_db.roles r WHERE r.Role_Id = LAST_INSERT_ID();
end
$$
DELIMITER ;
