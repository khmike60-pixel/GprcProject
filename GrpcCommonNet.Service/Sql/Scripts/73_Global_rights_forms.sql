-- =====================================================================
-- 73. Формы глобальных прав: процедуры
-- ---------------------------------------------------------------------
-- Выполнять после 72. В hubtrade добавляются процедуры Global_…: то же, что у
-- локальных прав, но с таблицами global_db. Процедуры и таблицы самой
-- global_db не меняются, данные скрипт не трогает: их меняет администратор
-- в формах. Отличия от локальных:
--   * субъект — только пользователь, без склада и организации;
--   * действий нет, все объекты — разделы с уровнями;
--   * код не должен совпадать с кодом локального объекта.
-- Скрипт можно выполнить повторно.
-- =====================================================================
SET NAMES utf8mb4;
SET @old_mode = @@SESSION.sql_mode;
SET SESSION sql_mode = 'STRICT_TRANS_TABLES';

DROP PROCEDURE IF EXISTS hubtrade.Global_CheckRightObjectCode;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Global_CheckRightObjectCode`(
  IN _Code VARCHAR(100))
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: код глобального объекта прав не должен совпадать с локальным.
-- Используется: Global_AddRightObject, Global_EditRightObject
-- ---------------------------------------------------------------------
  IF EXISTS (SELECT 1 FROM hubtrade.right_objects o WHERE o.Right_Object_Code = _Code) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Объект с таким кодом есть в локальных правах. Укажите другой код.';
  END IF;
end
$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.Global_SetParentsIds4RightObjects;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Global_SetParentsIds4RightObjects`(
  IN _RightObject_Id INT)      -- объект; NULL — все
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: пути в дереве прав (Right_Object_ParentIds — цепочка Id,
-- Right_Object_PathCode — цепочка наименований) у объекта и всех его
-- потомков.
-- Используется: Global_AddRightObject, Global_EditRightObject, Global_MoveRightObject
-- ---------------------------------------------------------------------
  UPDATE global_db.right_objects o
    JOIN (
      WITH RECURSIVE tree AS (
        SELECT r.Right_Object_Id,
               CAST(r.Right_Object_Id AS CHAR(1000)) AS ids,
               CAST(CONCAT(IFNULL(r.Right_Object_Name, ''), '   /  ') AS CHAR(4000)) AS path
          FROM global_db.right_objects r
         WHERE IFNULL(r.Right_Object_ParentId, 0) = 0
        UNION ALL
        SELECT c.Right_Object_Id,
               CONCAT(t.ids, ',', c.Right_Object_Id),
               CONCAT(t.path, ' ', IFNULL(c.Right_Object_Name, ''), '   /  ')
          FROM tree t
          JOIN global_db.right_objects c ON c.Right_Object_ParentId = t.Right_Object_Id
      )
      SELECT Right_Object_Id, ids, path FROM tree
    ) t ON t.Right_Object_Id = o.Right_Object_Id
     SET o.Right_Object_ParentIds = t.ids,
         o.Right_Object_PathCode = t.path
   WHERE _RightObject_Id IS NULL OR FIND_IN_SET(_RightObject_Id, t.ids) > 0;
end
$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.Global_AddRightObject;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Global_AddRightObject`(
  IN _ParentId INT,           -- 0 — верхний уровень
  IN _Name     VARCHAR(1000),
  IN _Code     VARCHAR(100))
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Добавляет глобальный объект прав. Возвращает его запись.
-- Использует: Global_CheckRightObjectCode, Global_SetParentsIds4RightObjects
-- Используется: PermissionRepository.AddRightObjectAsync
-- ---------------------------------------------------------------------
  DECLARE v_id INT;

  CALL hubtrade.Global_CheckRightObjectCode(_Code);

  INSERT INTO global_db.right_objects
     SET Right_Object_ParentId = _ParentId,
         Right_Object_Name = _Name,
         Right_Object_Code = _Code;
  SET v_id = LAST_INSERT_ID();

  CALL hubtrade.Global_SetParentsIds4RightObjects(v_id);

  SELECT * FROM global_db.right_objects WHERE Right_Object_Id = v_id;
end
$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.Global_EditRightObject;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Global_EditRightObject`(
  IN _Id                    INT,
  IN _ParentId              INT,
  IN _Name                  VARCHAR(500),
  IN _Code                  VARCHAR(100),
  IN _CheckAndApproveEnable TINYINT(1))
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Меняет глобальный объект прав.
-- Использует: Global_CheckRightObjectCode, Global_SetParentsIds4RightObjects
-- Используется: PermissionRepository.EditRightObjectAsync
-- ---------------------------------------------------------------------
  CALL hubtrade.Global_CheckRightObjectCode(_Code);

  UPDATE global_db.right_objects
     SET Right_Object_ParentId = _ParentId,
         Right_Object_Name = _Name,
         Right_Object_Code = _Code,
         Right_Object_CheckAndApproveEnable = _CheckAndApproveEnable
   WHERE Right_Object_Id = _Id;

  CALL hubtrade.Global_SetParentsIds4RightObjects(_Id);
end
$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.Global_MoveRightObject;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Global_MoveRightObject`(
  IN _Id       INT,      -- переносимый объект права
  IN _ParentId INT)      -- новый родитель; 0 — корень
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Переносит объект права вместе с потомками. В себя и в своего потомка
-- перенести нельзя.
-- Использует: Global_SetParentsIds4RightObjects
-- ---------------------------------------------------------------------
  DECLARE v_parent_ids VARCHAR(1000) DEFAULT NULL;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  START TRANSACTION;

  IF IFNULL(_ParentId, 0) <> 0 THEN
    SELECT MAX(o.Right_Object_ParentIds) INTO v_parent_ids
      FROM global_db.right_objects o
     WHERE o.Right_Object_Id = _ParentId;
    IF v_parent_ids IS NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Новый родитель не найден';
    END IF;
    IF FIND_IN_SET(_Id, v_parent_ids) > 0 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Объект нельзя перенести в себя или в свой вложенный объект';
    END IF;
  END IF;

  UPDATE global_db.right_objects
     SET Right_Object_ParentId = IFNULL(_ParentId, 0)
   WHERE Right_Object_Id = _Id;

  CALL hubtrade.Global_SetParentsIds4RightObjects(_Id);

  COMMIT;
end
$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.Global_GetRoleRights;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Global_GetRoleRights`(
  IN _Id            INT,      -- роль
  IN _RightObjectId INT)      -- объект вместе с вложенными; NULL — всё дерево
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Дерево объектов прав со значениями роли; нет записи — 0.
-- Используется: PermissionRepository.GetRoleRightsAsync, Global_EditRoleRight
-- ---------------------------------------------------------------------
  SELECT o.Right_Object_Id, o.Right_Object_ParentId, o.Right_Object_ParentIds, o.Right_Object_PathCode,
         o.Right_Object_IsGroup, 0 AS Right_Object_IsAction, o.Right_Object_Code, o.Right_Object_Name,
         o.Right_Object_CheckAndApproveEnable,
         IFNULL(rr.Right_Values_Value, 0)      AS Value,
         IFNULL(rr.Role_Right_CheckValue, 0)   AS CheckValue,
         IFNULL(rr.Role_Right_ApproveValue, 0) AS ApproveValue
    FROM global_db.right_objects o
    LEFT JOIN global_db.role_rights rr ON rr.Right_Object_Id = o.Right_Object_Id AND rr.Role_Id = _Id
   WHERE _RightObjectId IS NULL OR FIND_IN_SET(_RightObjectId, o.Right_Object_ParentIds) > 0
   ORDER BY o.Right_Object_PathCode;
end
$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.Global_AddNewRole;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Global_AddNewRole`(
  IN _Name VARCHAR(100))      -- наименование; пусто — «Новая роль N»
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Новая роль без прав. Возвращает её запись.
-- Используется: PermissionRepository.AddRoleAsync
-- ---------------------------------------------------------------------
  DECLARE v_name VARCHAR(100) DEFAULT NULLIF(TRIM(_Name), '');
  DECLARE v_number INT DEFAULT 1;

  IF v_name IS NULL THEN
    SET v_name = 'Новая роль 1';
    WHILE EXISTS (SELECT 1 FROM global_db.roles r WHERE r.Role_Name = v_name) DO
      SET v_number = v_number + 1;
      SET v_name = CONCAT('Новая роль ', v_number);
    END WHILE;
  END IF;

  INSERT INTO global_db.roles (Role_Name) VALUES (v_name);

  SELECT r.* FROM global_db.roles r WHERE r.Role_Id = LAST_INSERT_ID();
end
$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.Global_EditRole;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Global_EditRole`(
  IN _Id         INT,
  IN _Name       VARCHAR(100),
  IN _IsDefault  TINYINT(1),
  IN _IsChecked  TINYINT(1),
  IN _IsApproved TINYINT(1),
  IN _UserId     INT)            -- кто меняет (refers.m_user)
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Наименование, признак «по умолчанию» и отметки роли. Возвращает запись.
--   * Роль по умолчанию одна: у прежней признак снимается.
--   * Кто проверил и утвердил, запоминается при установке отметки и
--     очищается при снятии. У утверждённой роли проверку снять нельзя.
-- Используется: PermissionRepository.EditRoleAsync
-- ---------------------------------------------------------------------
  DECLARE v_checked  TINYINT(1) DEFAULT NULL;
  DECLARE v_approved TINYINT(1) DEFAULT NULL;
  DECLARE v_abbrev   VARCHAR(8) DEFAULT NULL;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  START TRANSACTION;

  SELECT IFNULL(MAX(r.Role_Checked), 0), IFNULL(MAX(r.Role_Approved), 0)
    INTO v_checked, v_approved
    FROM global_db.roles r
   WHERE r.Role_Id = _Id
  HAVING COUNT(*) > 0;

  IF v_checked IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Роль не найдена: её уже удалили';
  END IF;
  IF IFNULL(TRIM(_Name), '') = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Наименование роли не может быть пустым';
  END IF;
  IF v_checked = 1 AND IFNULL(_IsChecked, 0) = 0 AND IFNULL(_IsApproved, 0) = 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Роль утверждена: сначала снимите утверждение';
  END IF;

  SELECT MAX(u.UserAbbrev) INTO v_abbrev FROM refers.m_user u WHERE u.UserId = _UserId;

  IF _IsDefault = 1 THEN
    UPDATE global_db.roles SET Role_Default = 0 WHERE Role_Default = 1 AND Role_Id <> _Id;
  END IF;

  UPDATE global_db.roles r
     SET r.Role_Name       = TRIM(_Name),
         r.Role_Default    = IFNULL(_IsDefault, 0),
         r.Role_Checked    = IFNULL(_IsChecked, 0),
         r.Role_CheckedBy  = CASE WHEN IFNULL(_IsChecked, 0) = 0 THEN NULL
                                  WHEN v_checked = 0 THEN v_abbrev
                                  ELSE r.Role_CheckedBy END,
         r.Role_Approved   = IFNULL(_IsApproved, 0),
         r.Role_ApprovedBy = CASE WHEN IFNULL(_IsApproved, 0) = 0 THEN NULL
                                  WHEN v_approved = 0 THEN v_abbrev
                                  ELSE r.Role_ApprovedBy END
   WHERE r.Role_Id = _Id;

  COMMIT;

  SELECT r.* FROM global_db.roles r WHERE r.Role_Id = _Id;
end
$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.Global_DeleteRole;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Global_DeleteRole`(
  IN _Id INT)
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Удаляет роль вместе с её правами. Проверенная, утверждённая и
-- назначенная пользователям роль не удаляется.
-- Используется: PermissionRepository.DeleteRoleAsync
-- ---------------------------------------------------------------------
  DECLARE v_marked TINYINT(1) DEFAULT 0;
  DECLARE v_count  INT DEFAULT 0;
  DECLARE v_users  TEXT;
  DECLARE v_msg    VARCHAR(128);

  SELECT IFNULL(MAX(r.Role_Checked = 1 OR r.Role_Approved = 1), 0) INTO v_marked
    FROM global_db.roles r
   WHERE r.Role_Id = _Id;
  IF v_marked = 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Роль проверена или утверждена. Сначала снимите отметки.';
  END IF;

  SELECT COUNT(DISTINCT s.Subject_UserId), GROUP_CONCAT(DISTINCT u.UserName ORDER BY u.UserName SEPARATOR ', ')
    INTO v_count, v_users
    FROM global_db.subject_roles sr
    JOIN global_db.right_subjects s ON s.Subject_Id = sr.Right_Subject_Id
    LEFT JOIN refers.m_user u ON u.UserId = s.Subject_UserId
   WHERE sr.Role_Id = _Id;
  IF v_count > 0 THEN
    SET v_msg = CONCAT('Роль назначена пользователям (', v_count, '): ',
                       IF(CHAR_LENGTH(v_users) > 80, CONCAT(LEFT(v_users, 79), '…'), IFNULL(v_users, '')));
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  DELETE FROM global_db.roles WHERE Role_Id = _Id;
end
$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.Global_DuplicateRole;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Global_DuplicateRole`(
  IN _Id INT)      -- роль-образец
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Копия роли со всеми правами: «Наименование (копия)». Признак «по
-- умолчанию», отметки и пользователи не копируются. Возвращает запись.
-- Используется: PermissionRepository.DuplicateRoleAsync
-- ---------------------------------------------------------------------
  DECLARE v_source VARCHAR(100) DEFAULT NULL;
  DECLARE v_name   VARCHAR(100);
  DECLARE v_number INT DEFAULT 1;
  DECLARE v_id     INT;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  START TRANSACTION;

  SELECT MAX(r.Role_Name) INTO v_source FROM global_db.roles r WHERE r.Role_Id = _Id;
  IF v_source IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Роль не найдена: её уже удалили';
  END IF;

  SET v_name = CONCAT(LEFT(v_source, 85), ' (копия)');
  WHILE EXISTS (SELECT 1 FROM global_db.roles r WHERE r.Role_Name = v_name) DO
    SET v_number = v_number + 1;
    SET v_name = CONCAT(LEFT(v_source, 85), ' (копия ', v_number, ')');
  END WHILE;

  INSERT INTO global_db.roles (Role_Name) VALUES (v_name);
  SET v_id = LAST_INSERT_ID();

  INSERT INTO global_db.role_rights
    (Role_Id, Right_Object_Id, Right_Values_Value, Role_Right_CheckValue, Role_Right_ApproveValue)
  SELECT v_id, rr.Right_Object_Id, rr.Right_Values_Value, rr.Role_Right_CheckValue, rr.Role_Right_ApproveValue
    FROM global_db.role_rights rr
   WHERE rr.Role_Id = _Id;

  COMMIT;

  SELECT r.* FROM global_db.roles r WHERE r.Role_Id = v_id;
end
$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.Global_EditRoleRight;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Global_EditRoleRight`(
  IN _RoleId       INT,
  IN _RightId      INT,             -- объект права
  IN _Value        INT,             -- уровень (right_values)
  IN _CheckValue   TINYINT(1),      -- проверяет
  IN _ApproveValue TINYINT(1),      -- утверждает
  IN _WithNested   TINYINT(1))      -- 1 — тот же уровень всем вложенным объектам
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Право роли на объект.
--   * Вложенным объектам уровень передаётся по выбору (_WithNested).
--   * Отметки «Проверено» и «Утверждено» у роли снимаются.
-- Возвращает два набора: запись роли; права на объект и вложенные.
-- Использует: Global_GetRoleRights
-- Используется: PermissionRepository.EditRoleRightAsync
-- ---------------------------------------------------------------------
  DECLARE v_found     INT DEFAULT 0;
  DECLARE v_enable    TINYINT(1);

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  SET _Value = IFNULL(_Value, 0), _CheckValue = IFNULL(_CheckValue, 0), _ApproveValue = IFNULL(_ApproveValue, 0);

  START TRANSACTION;

  IF NOT EXISTS (SELECT 1 FROM global_db.roles r WHERE r.Role_Id = _RoleId) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Роль не найдена: её уже удалили';
  END IF;

  SELECT COUNT(*), MAX(o.Right_Object_CheckAndApproveEnable)
    INTO v_found, v_enable
    FROM global_db.right_objects o
   WHERE o.Right_Object_Id = _RightId;
  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Объект права не найден: его уже удалили';
  END IF;

  IF (_CheckValue = 1 OR _ApproveValue = 1) AND IFNULL(v_enable, 0) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Проверка и утверждение у этого объекта не предусмотрены';
  END IF;
  IF (_CheckValue = 1 OR _ApproveValue = 1) AND _Value = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Объект недоступен роли. Сначала дайте доступ к нему.';
  END IF;

  IF _Value = 0 THEN
    -- Объект и, если выбрано, вложенные
    DELETE rr
      FROM global_db.role_rights rr
      JOIN global_db.right_objects o ON o.Right_Object_Id = rr.Right_Object_Id
     WHERE rr.Role_Id = _RoleId
       AND (o.Right_Object_Id = _RightId
         OR (_WithNested = 1 AND FIND_IN_SET(_RightId, o.Right_Object_ParentIds) > 0));
  ELSE
    INSERT INTO global_db.role_rights
      (Role_Id, Right_Object_Id, Right_Values_Value, Role_Right_CheckValue, Role_Right_ApproveValue)
    VALUES (_RoleId, _RightId, _Value, _CheckValue, _ApproveValue)
    ON DUPLICATE KEY UPDATE Right_Values_Value = _Value,
                            Role_Right_CheckValue = _CheckValue,
                            Role_Right_ApproveValue = _ApproveValue;

    IF _WithNested = 1 THEN
      INSERT INTO global_db.role_rights (Role_Id, Right_Object_Id, Right_Values_Value)
      SELECT _RoleId, o.Right_Object_Id, _Value
        FROM global_db.right_objects o
       WHERE o.Right_Object_Id <> _RightId
         AND FIND_IN_SET(_RightId, o.Right_Object_ParentIds) > 0
      ON DUPLICATE KEY UPDATE Right_Values_Value = _Value;
    END IF;
  END IF;

  UPDATE global_db.roles
     SET Role_Checked = 0, Role_CheckedBy = NULL, Role_Approved = 0, Role_ApprovedBy = NULL
   WHERE Role_Id = _RoleId;

  COMMIT;

  SELECT r.* FROM global_db.roles r WHERE r.Role_Id = _RoleId;
  CALL hubtrade.Global_GetRoleRights(_RoleId, _RightId);
end
$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.Global_CheckLastAdmin;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Global_CheckLastAdmin`()
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: должен остаться хотя бы один незаблокированный администратор
-- глобальных прав, иначе права будет некому настроить.
-- Используется: Global_SaveSubject, Global_DeleteSubject
-- ---------------------------------------------------------------------
  IF NOT EXISTS (
       SELECT 1
         FROM global_db.right_subjects s
         JOIN refers.m_user u ON u.UserId = s.Subject_UserId AND IFNULL(u.IsBlockUser, 0) = 0
        WHERE s.Subject_IsAdmin = 1) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Это последний администратор глобальных прав. Сначала назначьте другого.';
  END IF;
end
$$
DELIMITER ;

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

DROP PROCEDURE IF EXISTS hubtrade.Global_DeleteSubject;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Global_DeleteSubject`(
  IN _Id INT)
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Удаляет субъект вместе с назначенными ему ролями. Пользователь и роли
-- остаются.
-- Использует: Global_CheckLastAdmin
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
    FROM global_db.right_subjects s
   WHERE s.Subject_Id = _Id;

  DELETE FROM global_db.right_subjects WHERE Subject_Id = _Id;
  IF v_admin = 1 THEN
    CALL hubtrade.Global_CheckLastAdmin();
  END IF;

  COMMIT;
end
$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.Global_GetSubjectRoles;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Global_GetSubjectRoles`(
  IN _Id INT)      -- субъект
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Все роли с признаком, назначена ли роль субъекту.
-- Используется: PermissionRepository.GetSubjectRolesAsync
-- ---------------------------------------------------------------------
  SELECT r.*,
         EXISTS (SELECT 1 FROM global_db.subject_roles sr
                  WHERE sr.Right_Subject_Id = _Id AND sr.Role_Id = r.Role_Id) AS IsAssigned
    FROM global_db.roles r
   ORDER BY r.Role_Name;
end
$$
DELIMITER ;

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

SET SESSION sql_mode = @old_mode;

-- ---------------------------------------------------------------------
-- Проверка
-- ---------------------------------------------------------------------
SELECT 'процедур не хватает' AS check_name, 19 - COUNT(*) AS must_be_0
  FROM information_schema.ROUTINES
 WHERE ROUTINE_SCHEMA = 'hubtrade' AND ROUTINE_NAME LIKE 'Global\_%';
