CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`SaveSubject`(
  IN _Id           INT,             -- субъект; 0 — новый
  IN _UserId       INT,             -- пользователь; у существующего не меняется
  IN _LocationId   INT,             -- склад, город, регион или страна; 0 — любой склад
  IN _OurCompanyId INT,             -- своя организация; 0 — любая
  IN _IsAdmin      TINYINT(1),      -- права не проверяются в пределах склада и организации
  IN _CopyFromId   INT)             -- новому — роли этого субъекта; 0 — роль по умолчанию
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Создаёт или меняет субъект локальных прав. Возвращает его запись.
-- Последнего администратора без ограничений снять или ограничить нельзя.
-- Использует: GetSubjects, CheckLastAdmin
-- Используется: PermissionRepository.SaveSubjectAsync
-- ---------------------------------------------------------------------
  DECLARE v_id INT DEFAULT IFNULL(_Id, 0);

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  SET _LocationId = NULLIF(_LocationId, 0), _OurCompanyId = NULLIF(_OurCompanyId, 0),
      _IsAdmin = IFNULL(_IsAdmin, 0), _CopyFromId = IFNULL(_CopyFromId, 0);

  START TRANSACTION;

  IF _LocationId IS NOT NULL AND NOT EXISTS (
       SELECT 1 FROM global_db.locations l WHERE l.location_id = _LocationId AND l.location_type IN (0, 1, 2)) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Укажите склад, город, регион или страну, а не место хранения';
  END IF;
  IF _OurCompanyId IS NOT NULL AND NOT EXISTS (
       SELECT 1 FROM refers.m_oursubject o WHERE o.ID_M_SUBJ = _OurCompanyId) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Это не своя организация';
  END IF;

  IF v_id = 0 THEN
    IF NOT EXISTS (SELECT 1 FROM refers.m_user u WHERE u.UserId = _UserId) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Укажите пользователя';
    END IF;

    INSERT INTO hubtrade.right_subjects (Subject_UserId, Location_Id, OurCompany_Id, Subject_IsAdmin)
    VALUES (_UserId, _LocationId, _OurCompanyId, _IsAdmin);
    SET v_id = LAST_INSERT_ID();

    IF _CopyFromId > 0 THEN
      INSERT INTO hubtrade.subject_roles (Role_Id, Right_Subject_Id)
      SELECT sr.Role_Id, v_id
        FROM hubtrade.subject_roles sr
       WHERE sr.Right_Subject_Id = _CopyFromId AND sr.Role_Id IS NOT NULL;
    ELSE
      INSERT INTO hubtrade.subject_roles (Role_Id, Right_Subject_Id)
      SELECT r.Role_Id, v_id FROM hubtrade.roles r WHERE r.Role_Default = 1;
    END IF;
  ELSE
    IF NOT EXISTS (SELECT 1 FROM hubtrade.right_subjects s WHERE s.Subject_Id = v_id) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Субъект не найден: его уже удалили';
    END IF;

    UPDATE hubtrade.right_subjects s
       SET s.Location_Id = _LocationId, s.OurCompany_Id = _OurCompanyId, s.Subject_IsAdmin = _IsAdmin
     WHERE s.Subject_Id = v_id;

    CALL hubtrade.CheckLastAdmin();
  END IF;

  COMMIT;

  CALL hubtrade.GetSubjects(v_id);
end
