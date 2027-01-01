DROP PROCEDURE IF EXISTS hubtrade.Global_GetSubjects;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Global_GetSubjects`(
  IN _Id INT)
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Субъекты глобальных прав: субъект — пользователь, без склада и организации
-- (они возвращаются пустыми, чтобы набор был как у GetSubjects).
-- _Id — субъект; NULL — все. RoleNames — роли через запятую.
-- Используется: PermissionRepository.GetListSubjectAsync, Global_SaveSubject,
-- Global_SetSubjectRole
-- ---------------------------------------------------------------------
  SELECT s.Subject_Id, s.Subject_UserId, s.Subject_IsAdmin, NULL AS Location_Id, NULL AS OurCompany_Id,
         u.UserName, u.UserAbbrev, IFNULL(u.IsBlockUser, 0) + 0 AS IsBlocked,
         p.MCODE_SUBJ AS PersonName, NULL AS LocationName, NULL AS OurCompanyName,
         (SELECT GROUP_CONCAT(r.Role_Name ORDER BY r.Role_Name SEPARATOR ', ')
            FROM global_db.subject_roles sr
            JOIN global_db.roles r ON r.Role_Id = sr.Role_Id
           WHERE sr.Right_Subject_Id = s.Subject_Id) AS RoleNames
    FROM global_db.right_subjects s
    LEFT JOIN refers.m_user u ON u.UserId = s.Subject_UserId
    LEFT JOIN global_db.m_subject p ON p.ID_M_SUBJ = u.ID_M_SUBJ
   WHERE _Id IS NULL OR s.Subject_Id = _Id
   ORDER BY p.MCODE_SUBJ, u.UserName, s.Subject_Id;
end
$$
DELIMITER ;
