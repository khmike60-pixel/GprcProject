CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`IsRightObjectHasForeignKey`(
  _Id INT)      -- объект права
    RETURNS TINYINT(1)
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- 1 — объект права есть хотя бы у одной роли. Запись «Недоступен» без
-- проверки и утверждения правом не считается.
-- Используется: PermissionRepository.DeleteRightObjectAsync
-- ---------------------------------------------------------------------
  RETURN EXISTS (
    SELECT 1
      FROM hubtrade.role_rights r
     WHERE r.Right_Object_Id = _Id
       AND (r.Right_Values_Value > 0 OR r.Role_Right_CheckValue = 1 OR r.Role_Right_ApproveValue = 1));
end
