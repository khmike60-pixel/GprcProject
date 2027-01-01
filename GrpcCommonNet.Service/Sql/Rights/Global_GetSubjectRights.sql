DROP PROCEDURE IF EXISTS hubtrade.Global_GetSubjectRights;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Global_GetSubjectRights`(
  IN _Id INT)      -- субъект
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Итоговые права субъекта: наибольшее по всем его ролям; у администратора —
-- всё. Набор тот же, что у GetRoleRights.
-- Используется: PermissionRepository.GetSubjectRightsAsync
-- ---------------------------------------------------------------------
  DECLARE v_admin TINYINT(1) DEFAULT 0;

  SELECT IFNULL(MAX(s.Subject_IsAdmin), 0) INTO v_admin
    FROM global_db.right_subjects s
   WHERE s.Subject_Id = _Id;

  SELECT o.Right_Object_Id, o.Right_Object_ParentId, o.Right_Object_ParentIds, o.Right_Object_PathCode,
         o.Right_Object_IsGroup, 0 AS Right_Object_IsAction, o.Right_Object_Code, o.Right_Object_Name,
         o.Right_Object_CheckAndApproveEnable,
         IF(v_admin = 1, 30, IFNULL(r.Value, 0)) AS Value,
         IF(v_admin = 1, IFNULL(o.Right_Object_CheckAndApproveEnable, 0), IFNULL(r.CheckValue, 0))   AS CheckValue,
         IF(v_admin = 1, IFNULL(o.Right_Object_CheckAndApproveEnable, 0), IFNULL(r.ApproveValue, 0)) AS ApproveValue
    FROM global_db.right_objects o
    LEFT JOIN (
      SELECT rr.Right_Object_Id, MAX(rr.Right_Values_Value) AS Value,
             MAX(rr.Role_Right_CheckValue) AS CheckValue, MAX(rr.Role_Right_ApproveValue) AS ApproveValue
        FROM global_db.subject_roles sr
        JOIN global_db.role_rights rr ON rr.Role_Id = sr.Role_Id
       WHERE sr.Right_Subject_Id = _Id
       GROUP BY rr.Right_Object_Id
    ) r ON r.Right_Object_Id = o.Right_Object_Id
   ORDER BY o.Right_Object_PathCode;
end
$$
DELIMITER ;
