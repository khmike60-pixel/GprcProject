CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`GetSubjectId`(
  _UserId INT)      -- пользователь (refers.m_user)
    RETURNS INT
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Субъект локальных прав пользователя. Строк у пользователя может быть
-- несколько (разные склады и организации): возвращается самая общая —
-- «любой склад, любая организация», иначе первая. Нет ни одной — 0.
-- Используется: PermissionRepository.GetSubjectsAsync
-- ---------------------------------------------------------------------
  DECLARE v_subject_id INT DEFAULT 0;

  SELECT IFNULL((
    SELECT s.Subject_Id
      FROM hubtrade.right_subjects s
     WHERE s.Subject_UserId = _UserId
     ORDER BY (s.Location_Id IS NULL) + (s.OurCompany_Id IS NULL) DESC, s.Subject_Id
     LIMIT 1), 0) INTO v_subject_id;

  RETURN v_subject_id;
end
