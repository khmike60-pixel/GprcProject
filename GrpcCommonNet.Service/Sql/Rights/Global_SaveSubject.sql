DROP PROCEDURE IF EXISTS hubtrade.Global_SaveSubject;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Global_SaveSubject`(
  IN _Id         INT,             -- субъект; 0 — новый
  IN _UserId     INT,             -- пользователь; у существующего не меняется
  IN _IsAdmin    TINYINT(1),      -- права не проверяются
  IN _CopyFromId INT              -- новому — роли этого субъекта; 0 — роль по умолчанию
)
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Создаёт или меняет субъект глобальных прав. Возвращает его запись.
-- У пользователя один субъект. Последнего администратора снять нельзя.
-- Использует: Global_GetSubjects, Global_CheckLastAdmin
-- Используется: PermissionRepository.SaveSubjectAsync
-- ---------------------------------------------------------------------
  DECLARE v_id INT DEFAULT IFNULL(_Id, 0);

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  SET _IsAdmin = IFNULL(_IsAdmin, 0), _CopyFromId = IFNULL(_CopyFromId, 0);

  START TRANSACTION;

  IF v_id = 0 THEN
    IF NOT EXISTS (SELECT 1 FROM refers.m_user u WHERE u.UserId = _UserId) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Укажите пользователя';
    END IF;

    INSERT INTO global_db.right_subjects (Subject_UserId, Subject_IsAdmin) VALUES (_UserId, _IsAdmin);
    SET v_id = LAST_INSERT_ID();

    IF _CopyFromId > 0 THEN
      INSERT INTO global_db.subject_roles (Role_Id, Right_Subject_Id)
      SELECT sr.Role_Id, v_id
        FROM global_db.subject_roles sr
       WHERE sr.Right_Subject_Id = _CopyFromId AND sr.Role_Id IS NOT NULL;
    ELSE
      INSERT INTO global_db.subject_roles (Role_Id, Right_Subject_Id)
      SELECT r.Role_Id, v_id FROM global_db.roles r WHERE r.Role_Default = 1;
    END IF;
  ELSE
    IF NOT EXISTS (SELECT 1 FROM global_db.right_subjects s WHERE s.Subject_Id = v_id) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Субъект не найден: его уже удалили';
    END IF;

    UPDATE global_db.right_subjects s SET s.Subject_IsAdmin = _IsAdmin WHERE s.Subject_Id = v_id;

    CALL hubtrade.Global_CheckLastAdmin();
  END IF;

  COMMIT;

  CALL hubtrade.Global_GetSubjects(v_id);
end
$$
DELIMITER ;
