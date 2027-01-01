DROP PROCEDURE IF EXISTS hubtrade.Global_DuplicateRole;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Global_DuplicateRole`(
  IN _Id INT)      -- роль-образец
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Копия роли со всеми правами: «Наименование (копия)». Признак «по
-- умолчанию», отметки и пользователи не копируются. Возвращает запись.
-- Используется: PermissionRepository.DuplicateRoleAsync
-- ---------------------------------------------------------------------
  DECLARE v_source VARCHAR(100) DEFAULT NULL;
  DECLARE v_name   VARCHAR(100);
  DECLARE v_number INT DEFAULT 1;
  DECLARE v_id     INT;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  START TRANSACTION;

  SELECT MAX(r.Role_Name) INTO v_source FROM global_db.roles r WHERE r.Role_Id = _Id;
  IF v_source IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Роль не найдена: её уже удалили';
  END IF;

  SET v_name = CONCAT(LEFT(v_source, 85), ' (копия)');
  WHILE EXISTS (SELECT 1 FROM global_db.roles r WHERE r.Role_Name = v_name) DO
    SET v_number = v_number + 1;
    SET v_name = CONCAT(LEFT(v_source, 85), ' (копия ', v_number, ')');
  END WHILE;

  INSERT INTO global_db.roles (Role_Name) VALUES (v_name);
  SET v_id = LAST_INSERT_ID();

  INSERT INTO global_db.role_rights
    (Role_Id, Right_Object_Id, Right_Values_Value, Role_Right_CheckValue, Role_Right_ApproveValue)
  SELECT v_id, rr.Right_Object_Id, rr.Right_Values_Value, rr.Role_Right_CheckValue, rr.Role_Right_ApproveValue
    FROM global_db.role_rights rr
   WHERE rr.Role_Id = _Id;

  COMMIT;

  SELECT r.* FROM global_db.roles r WHERE r.Role_Id = v_id;
end
$$
DELIMITER ;
