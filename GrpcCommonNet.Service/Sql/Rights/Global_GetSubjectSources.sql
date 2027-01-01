DROP PROCEDURE IF EXISTS hubtrade.Global_GetSubjectSources;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Global_GetSubjectSources`()
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Список для формы субъекта глобальных прав: пользователи, кроме
-- заблокированных и тех, у кого субъект уже есть.
-- Используется: PermissionRepository.GetSubjectSourcesAsync
-- ---------------------------------------------------------------------
  SELECT u.UserId AS id, IFNULL(p.MCODE_SUBJ, u.UserName) AS name, u.UserName AS note
    FROM refers.m_user u
    LEFT JOIN global_db.m_subject p ON p.ID_M_SUBJ = u.ID_M_SUBJ
   WHERE IFNULL(u.IsBlockUser, 0) = 0
     AND NOT EXISTS (SELECT 1 FROM global_db.right_subjects s WHERE s.Subject_UserId = u.UserId)
   ORDER BY 2, 3;
end
$$
DELIMITER ;
