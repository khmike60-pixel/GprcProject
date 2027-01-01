DROP PROCEDURE IF EXISTS hubtrade.Global_SetSubjectRole;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Global_SetSubjectRole`(
  IN _SubjectId INT,
  IN _RoleId    INT,
  IN _Assigned  TINYINT(1))      -- 1 — назначить, 0 — снять
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Назначает субъекту роль или снимает её. Возвращает запись субъекта.
-- Использует: Global_GetSubjects
-- Используется: PermissionRepository.SetSubjectRoleAsync
-- ---------------------------------------------------------------------
  IF NOT EXISTS (SELECT 1 FROM global_db.right_subjects s WHERE s.Subject_Id = _SubjectId) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Субъект не найден: его уже удалили';
  END IF;

  IF _Assigned = 1 THEN
    IF NOT EXISTS (SELECT 1 FROM global_db.roles r WHERE r.Role_Id = _RoleId) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Роль не найдена: её уже удалили';
    END IF;
    INSERT INTO global_db.subject_roles (Role_Id, Right_Subject_Id)
    SELECT _RoleId, _SubjectId FROM DUAL
     WHERE NOT EXISTS (SELECT 1 FROM global_db.subject_roles sr
                        WHERE sr.Role_Id = _RoleId AND sr.Right_Subject_Id = _SubjectId);
  ELSE
    DELETE FROM global_db.subject_roles WHERE Role_Id = _RoleId AND Right_Subject_Id = _SubjectId;
  END IF;

  CALL hubtrade.Global_GetSubjects(_SubjectId);
end
$$
DELIMITER ;
