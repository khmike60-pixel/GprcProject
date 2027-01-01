CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`GetSubjectSources`()
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Списки для формы субъекта, три набора (id, name, note):
--   1) пользователи, кроме заблокированных;
--   2) склады и места, в которых они находятся (город, регион, страна);
--   3) действующие свои организации.
-- Уже выбранные у субъектов значения есть в списках всегда.
-- Используется: PermissionRepository.GetSubjectSourcesAsync
-- ---------------------------------------------------------------------
  SELECT u.UserId AS id, IFNULL(p.MCODE_SUBJ, u.UserName) AS name, u.UserName AS note
    FROM refers.m_user u
    LEFT JOIN global_db.m_subject p ON p.ID_M_SUBJ = u.ID_M_SUBJ
   WHERE IFNULL(u.IsBlockUser, 0) = 0
      OR EXISTS (SELECT 1 FROM hubtrade.right_subjects s WHERE s.Subject_UserId = u.UserId)
   ORDER BY 2, 3;

  SELECT l.location_id AS id, l.location_names AS name,
         CASE l.location_type WHEN 2 THEN 'Склад' WHEN 1 THEN 'Город, регион' ELSE 'Страна' END AS note
    FROM global_db.locations l
   WHERE l.location_type IN (0, 1, 2)
     AND EXISTS (SELECT 1 FROM global_db.locations w
                  WHERE w.location_type = 2 AND FIND_IN_SET(l.location_id, w.location_ids) > 0)
   ORDER BY l.location_names;

  SELECT m.ID_M_SUBJ AS id, m.MCODE_SUBJ AS name, IFNULL(MAX(o.Code), '') AS note
    FROM refers.m_oursubject o
    JOIN global_db.m_subject m ON m.ID_M_SUBJ = o.ID_M_SUBJ
   WHERE o.Active <> 0
      OR EXISTS (SELECT 1 FROM hubtrade.right_subjects s WHERE s.OurCompany_Id = m.ID_M_SUBJ)
   GROUP BY m.ID_M_SUBJ, m.MCODE_SUBJ
   ORDER BY m.MCODE_SUBJ;
end
