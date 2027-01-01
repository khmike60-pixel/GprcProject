CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`GetRoleRights`(
  IN _Id            INT,      -- роль
  IN _RightObjectId INT)      -- объект вместе с вложенными; NULL — всё дерево
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Дерево объектов прав со значениями роли; нет записи — 0.
-- Используется: PermissionRepository.GetRoleRightsAsync, EditRoleRight
-- ---------------------------------------------------------------------
  SELECT o.Right_Object_Id, o.Right_Object_ParentId, o.Right_Object_ParentIds, o.Right_Object_PathCode,
         o.Right_Object_IsGroup, o.Right_Object_IsAction, o.Right_Object_Code, o.Right_Object_Name,
         o.Right_Object_CheckAndApproveEnable,
         IFNULL(rr.Right_Values_Value, 0)      AS Value,
         IFNULL(rr.Role_Right_CheckValue, 0)   AS CheckValue,
         IFNULL(rr.Role_Right_ApproveValue, 0) AS ApproveValue
    FROM hubtrade.right_objects o
    LEFT JOIN hubtrade.role_rights rr ON rr.Right_Object_Id = o.Right_Object_Id AND rr.Role_Id = _Id
   WHERE _RightObjectId IS NULL OR FIND_IN_SET(_RightObjectId, o.Right_Object_ParentIds) > 0
   ORDER BY o.Right_Object_PathCode;
end
