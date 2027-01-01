DROP PROCEDURE IF EXISTS hubtrade.Global_GetSubjectRoles;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Global_GetSubjectRoles`(
  IN _Id INT)      -- субъект
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Все роли с признаком, назначена ли роль субъекту.
-- Используется: PermissionRepository.GetSubjectRolesAsync
-- ---------------------------------------------------------------------
  SELECT r.*,
         EXISTS (SELECT 1 FROM global_db.subject_roles sr
                  WHERE sr.Right_Subject_Id = _Id AND sr.Role_Id = r.Role_Id) AS IsAssigned
    FROM global_db.roles r
   ORDER BY r.Role_Name;
end
$$
DELIMITER ;
