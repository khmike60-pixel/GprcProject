DROP PROCEDURE IF EXISTS hubtrade.EditRightObject;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`EditRightObject`(
  IN _Id                    INT,
  IN _ParentId              INT,
  IN _Name                  VARCHAR(500),
  IN _Code                  VARCHAR(100),
  IN _CheckAndApproveEnable TINYINT(1))
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Меняет локальный объект прав.
-- Использует: CheckRightObjectCode, SetParentsIds4RightObjects
-- Используется: PermissionRepository.EditRightObjectAsync
-- ---------------------------------------------------------------------
  CALL hubtrade.CheckRightObjectCode(_Code);

  UPDATE hubtrade.right_objects
     SET Right_Object_ParentId = _ParentId,
         Right_Object_Name = _Name,
         Right_Object_Code = _Code,
         Right_Object_CheckAndApproveEnable = _CheckAndApproveEnable
   WHERE Right_Object_Id = _Id;

  CALL hubtrade.SetParentsIds4RightObjects(_Id);
end
$$
DELIMITER ;
