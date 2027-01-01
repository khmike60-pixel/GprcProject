CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`GetSubjectRoles`(
  IN _Id INT)      -- субъект
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Все роли с признаком, назначена ли роль субъекту.
-- Используется: PermissionRepository.GetSubjectRolesAsync
-- ---------------------------------------------------------------------
  SELECT r.*,
         EXISTS (SELECT 1 FROM hubtrade.subject_roles sr
                  WHERE sr.Right_Subject_Id = _Id AND sr.Role_Id = r.Role_Id) AS IsAssigned
    FROM hubtrade.roles r
   ORDER BY r.Role_Name;
end
