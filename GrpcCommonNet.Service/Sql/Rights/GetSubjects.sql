CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`GetSubjects`(
  IN _Id INT)      -- субъект; NULL — все
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Субъекты локальных прав: пользователь + склад + своя организация.
-- Пустой склад или организация — «любой». RoleNames — роли через запятую.
-- Используется: PermissionRepository.GetListSubjectAsync, SaveSubject,
-- SetSubjectRole
-- ---------------------------------------------------------------------
  SELECT s.Subject_Id, s.Subject_UserId, s.Subject_IsAdmin, s.Location_Id, s.OurCompany_Id,
         u.UserName, u.UserAbbrev, IFNULL(u.IsBlockUser, 0) + 0 AS IsBlocked,
         p.MCODE_SUBJ AS PersonName,
         l.location_names AS LocationName,
         c.MCODE_SUBJ AS OurCompanyName,
         (SELECT GROUP_CONCAT(r.Role_Name ORDER BY r.Role_Name SEPARATOR ', ')
            FROM hubtrade.subject_roles sr
            JOIN hubtrade.roles r ON r.Role_Id = sr.Role_Id
           WHERE sr.Right_Subject_Id = s.Subject_Id) AS RoleNames
    FROM hubtrade.right_subjects s
    LEFT JOIN refers.m_user u ON u.UserId = s.Subject_UserId
    LEFT JOIN global_db.m_subject p ON p.ID_M_SUBJ = u.ID_M_SUBJ
    LEFT JOIN global_db.locations l ON l.location_id = s.Location_Id
    LEFT JOIN global_db.m_subject c ON c.ID_M_SUBJ = s.OurCompany_Id
   WHERE _Id IS NULL OR s.Subject_Id = _Id
   ORDER BY p.MCODE_SUBJ, u.UserName, l.location_names, c.MCODE_SUBJ, s.Subject_Id;
end
