-- =====================================================================
-- 66. Субъекты локальных прав: процедуры формы «Субъекты прав»
-- ---------------------------------------------------------------------
-- Выполнять после 65. Меняется только hubtrade; таблиц, данных и триггеров нет.
--   * GetSubjects       — субъекты со складом, организацией и ролями.
--   * GetSubjectSources — списки пользователей, складов и организаций.
--   * SaveSubject       — создание (роли по умолчанию или копия) и правка.
--   * DeleteSubject     — удаление вместе с назначенными ролями.
--   * CheckLastAdmin    — последний администратор без ограничений остаётся.
--   * GetSubjectRoles, SetSubjectRole — роли субъекта.
--   * GetSubjectRights  — итоговые права.
-- Удаляются прежние процедуры и функции, которые они заменяют; программа их
-- не вызывает. Скрипт можно выполнить повторно.
-- =====================================================================
SET NAMES utf8mb4;
SET @old_mode = @@SESSION.sql_mode;
SET SESSION sql_mode = 'STRICT_TRANS_TABLES';

DROP PROCEDURE IF EXISTS hubtrade.AddSubject;
DROP PROCEDURE IF EXISTS hubtrade.EditSubject;
DROP PROCEDURE IF EXISTS hubtrade.AddSubjectRole;
DROP PROCEDURE IF EXISTS hubtrade.DeleteSubjectRole;
DROP PROCEDURE IF EXISTS hubtrade.GetSubjectEditModel;
DROP PROCEDURE IF EXISTS hubtrade.GetSubjectRightsOverview;
DROP FUNCTION IF EXISTS hubtrade.CanDeleteSubject;
DROP FUNCTION IF EXISTS hubtrade.IsSubjectExists;
DROP FUNCTION IF EXISTS hubtrade.IsSubjectRoleExists;

DROP PROCEDURE IF EXISTS hubtrade.CheckLastAdmin;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`CheckLastAdmin`()
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: должен остаться хотя бы один незаблокированный администратор
-- «любой склад, любая организация», иначе права будет некому настроить.
-- Используется: SaveSubject, DeleteSubject
-- ---------------------------------------------------------------------
  IF NOT EXISTS (
       SELECT 1
         FROM hubtrade.right_subjects s
         JOIN refers.m_user u ON u.UserId = s.Subject_UserId AND IFNULL(u.IsBlockUser, 0) = 0
        WHERE s.Subject_IsAdmin = 1 AND s.Location_Id IS NULL AND s.OurCompany_Id IS NULL) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Это последний администратор без ограничений. Сначала назначьте другого.';
  END IF;
end
$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.GetSubjects;
DELIMITER $$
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
$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.GetSubjectSources;
DELIMITER $$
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
$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.SaveSubject;
DELIMITER $$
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
$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.DeleteSubject;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DeleteSubject`(
  IN _Id INT)
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Удаляет субъект вместе с назначенными ему ролями. Пользователь и роли
-- остаются.
-- Использует: CheckLastAdmin
-- Используется: PermissionRepository.DeleteSubjectAsync
-- ---------------------------------------------------------------------
  DECLARE v_admin TINYINT(1) DEFAULT 0;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  START TRANSACTION;

  SELECT IFNULL(MAX(s.Subject_IsAdmin), 0) INTO v_admin
    FROM hubtrade.right_subjects s
   WHERE s.Subject_Id = _Id;

  DELETE FROM hubtrade.right_subjects WHERE Subject_Id = _Id;
  IF v_admin = 1 THEN
    CALL hubtrade.CheckLastAdmin();
  END IF;

  COMMIT;
end
$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.GetSubjectRoles;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`GetSubjectRoles`(
  IN _Id INT)      -- субъект
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Все роли с признаком, назначена ли роль субъекту.
-- Используется: PermissionRepository.GetSubjectRolesAsync
-- ---------------------------------------------------------------------
  SELECT r.*,
         EXISTS (SELECT 1 FROM hubtrade.subject_roles sr
                  WHERE sr.Right_Subject_Id = _Id AND sr.Role_Id = r.Role_Id) AS IsAssigned
    FROM hubtrade.roles r
   ORDER BY r.Role_Name;
end
$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.SetSubjectRole;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`SetSubjectRole`(
  IN _SubjectId INT,
  IN _RoleId    INT,
  IN _Assigned  TINYINT(1))      -- 1 — назначить, 0 — снять
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Назначает субъекту роль или снимает её. Возвращает запись субъекта.
-- Использует: GetSubjects
-- Используется: PermissionRepository.SetSubjectRoleAsync
-- ---------------------------------------------------------------------
  IF NOT EXISTS (SELECT 1 FROM hubtrade.right_subjects s WHERE s.Subject_Id = _SubjectId) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Субъект не найден: его уже удалили';
  END IF;

  IF _Assigned = 1 THEN
    IF NOT EXISTS (SELECT 1 FROM hubtrade.roles r WHERE r.Role_Id = _RoleId) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Роль не найдена: её уже удалили';
    END IF;
    INSERT INTO hubtrade.subject_roles (Role_Id, Right_Subject_Id)
    SELECT _RoleId, _SubjectId FROM DUAL
     WHERE NOT EXISTS (SELECT 1 FROM hubtrade.subject_roles sr
                        WHERE sr.Role_Id = _RoleId AND sr.Right_Subject_Id = _SubjectId);
  ELSE
    DELETE FROM hubtrade.subject_roles WHERE Role_Id = _RoleId AND Right_Subject_Id = _SubjectId;
  END IF;

  CALL hubtrade.GetSubjects(_SubjectId);
end
$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.GetSubjectRights;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`GetSubjectRights`(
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
    FROM hubtrade.right_subjects s
   WHERE s.Subject_Id = _Id;

  SELECT o.Right_Object_Id, o.Right_Object_ParentId, o.Right_Object_ParentIds, o.Right_Object_PathCode,
         o.Right_Object_IsGroup, o.Right_Object_IsAction, o.Right_Object_Code, o.Right_Object_Name,
         o.Right_Object_CheckAndApproveEnable,
         IF(v_admin = 1, 30, IFNULL(r.Value, 0)) AS Value,
         IF(v_admin = 1, IFNULL(o.Right_Object_CheckAndApproveEnable, 0), IFNULL(r.CheckValue, 0))   AS CheckValue,
         IF(v_admin = 1, IFNULL(o.Right_Object_CheckAndApproveEnable, 0), IFNULL(r.ApproveValue, 0)) AS ApproveValue
    FROM hubtrade.right_objects o
    LEFT JOIN (
      SELECT rr.Right_Object_Id, MAX(rr.Right_Values_Value) AS Value,
             MAX(rr.Role_Right_CheckValue) AS CheckValue, MAX(rr.Role_Right_ApproveValue) AS ApproveValue
        FROM hubtrade.subject_roles sr
        JOIN hubtrade.role_rights rr ON rr.Role_Id = sr.Role_Id
       WHERE sr.Right_Subject_Id = _Id
       GROUP BY rr.Right_Object_Id
    ) r ON r.Right_Object_Id = o.Right_Object_Id
   ORDER BY o.Right_Object_PathCode;
end
$$
DELIMITER ;

SET SESSION sql_mode = @old_mode;

-- ---------------------------------------------------------------------
-- Проверка
-- ---------------------------------------------------------------------
SELECT 'процедур не хватает' AS check_name, 8 - COUNT(*) AS must_be_0
  FROM information_schema.ROUTINES
 WHERE ROUTINE_SCHEMA = 'hubtrade' AND ROUTINE_TYPE = 'PROCEDURE'
   AND ROUTINE_NAME IN ('CheckLastAdmin', 'GetSubjects', 'GetSubjectSources', 'SaveSubject', 'DeleteSubject', 'GetSubjectRoles', 'SetSubjectRole', 'GetSubjectRights')
UNION ALL
SELECT 'нет администратора без ограничений', NOT EXISTS (
  SELECT 1 FROM hubtrade.right_subjects s
    JOIN refers.m_user u ON u.UserId = s.Subject_UserId AND IFNULL(u.IsBlockUser, 0) = 0
   WHERE s.Subject_IsAdmin = 1 AND s.Location_Id IS NULL AND s.OurCompany_Id IS NULL);
