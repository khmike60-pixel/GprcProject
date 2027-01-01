-- =====================================================================
-- 65. Роли локальных прав: процедуры формы «Роли»
-- ---------------------------------------------------------------------
-- Выполнять после 64. Меняется только hubtrade; таблиц и триггеров нет.
--   * AddNewRole     — без наименования даёт «Новая роль N».
--   * EditRole       — роль по умолчанию одна, у прежней признак снимается.
--   * DeleteRole     — проверенная, утверждённая или назначенная
--                      пользователям роль не удаляется.
--   * DuplicateRole  — новая: копия роли с правами (вместо CopyRoleRights).
--   * GetRoleRights  — отдаёт значения числами и признак действия.
--   * EditRoleRight  — уровень передаётся только вложенным разделам и только
--                      по запросу; отметки роли снимаются.
-- Старая CopyRoleRights удаляется. Скрипт можно выполнить повторно.
-- =====================================================================
SET NAMES utf8mb4;
SET @old_mode = @@SESSION.sql_mode;
SET SESSION sql_mode = 'STRICT_TRANS_TABLES';

DROP PROCEDURE IF EXISTS hubtrade.CopyRoleRights;

DROP PROCEDURE IF EXISTS hubtrade.AddNewRole;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`AddNewRole`(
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
    WHILE EXISTS (SELECT 1 FROM hubtrade.roles r WHERE r.Role_Name = v_name) DO
      SET v_number = v_number + 1;
      SET v_name = CONCAT('Новая роль ', v_number);
    END WHILE;
  END IF;

  INSERT INTO hubtrade.roles (Role_Name) VALUES (v_name);

  SELECT r.* FROM hubtrade.roles r WHERE r.Role_Id = LAST_INSERT_ID();
end
$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.EditRole;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`EditRole`(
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
    FROM hubtrade.roles r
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
    UPDATE hubtrade.roles SET Role_Default = 0 WHERE Role_Default = 1 AND Role_Id <> _Id;
  END IF;

  UPDATE hubtrade.roles r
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

  SELECT r.* FROM hubtrade.roles r WHERE r.Role_Id = _Id;
end
$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.DeleteRole;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DeleteRole`(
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
    FROM hubtrade.roles r
   WHERE r.Role_Id = _Id;
  IF v_marked = 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Роль проверена или утверждена. Сначала снимите отметки.';
  END IF;

  SELECT COUNT(DISTINCT s.Subject_UserId), GROUP_CONCAT(DISTINCT u.UserName ORDER BY u.UserName SEPARATOR ', ')
    INTO v_count, v_users
    FROM hubtrade.subject_roles sr
    JOIN hubtrade.right_subjects s ON s.Subject_Id = sr.Right_Subject_Id
    LEFT JOIN refers.m_user u ON u.UserId = s.Subject_UserId
   WHERE sr.Role_Id = _Id;
  IF v_count > 0 THEN
    SET v_msg = CONCAT('Роль назначена пользователям (', v_count, '): ',
                       IF(CHAR_LENGTH(v_users) > 80, CONCAT(LEFT(v_users, 79), '…'), IFNULL(v_users, '')));
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  DELETE FROM hubtrade.roles WHERE Role_Id = _Id;
end
$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.DuplicateRole;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DuplicateRole`(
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

  SELECT MAX(r.Role_Name) INTO v_source FROM hubtrade.roles r WHERE r.Role_Id = _Id;
  IF v_source IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Роль не найдена: её уже удалили';
  END IF;

  SET v_name = CONCAT(LEFT(v_source, 85), ' (копия)');
  WHILE EXISTS (SELECT 1 FROM hubtrade.roles r WHERE r.Role_Name = v_name) DO
    SET v_number = v_number + 1;
    SET v_name = CONCAT(LEFT(v_source, 85), ' (копия ', v_number, ')');
  END WHILE;

  INSERT INTO hubtrade.roles (Role_Name) VALUES (v_name);
  SET v_id = LAST_INSERT_ID();

  INSERT INTO hubtrade.role_rights
    (Role_Id, Right_Object_Id, Right_Values_Value, Role_Right_CheckValue, Role_Right_ApproveValue)
  SELECT v_id, rr.Right_Object_Id, rr.Right_Values_Value, rr.Role_Right_CheckValue, rr.Role_Right_ApproveValue
    FROM hubtrade.role_rights rr
   WHERE rr.Role_Id = _Id;

  COMMIT;

  SELECT r.* FROM hubtrade.roles r WHERE r.Role_Id = v_id;
end
$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.GetRoleRights;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`GetRoleRights`(
  IN _Id            INT,      -- роль
  IN _RightObjectId INT)      -- объект вместе с вложенными; NULL — всё дерево
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Дерево объектов прав со значениями роли; нет записи — 0.
-- Используется: PermissionRepository.GetRoleRightsAsync, EditRoleRight
-- ---------------------------------------------------------------------
  SELECT o.Right_Object_Id, o.Right_Object_ParentId, o.Right_Object_ParentIds, o.Right_Object_PathCode,
         o.Right_Object_IsGroup, o.Right_Object_IsAction, o.Right_Object_Code, o.Right_Object_Name,
         o.Right_Object_CheckAndApproveEnable,
         IFNULL(rr.Right_Values_Value, 0)      AS Value,
         IFNULL(rr.Role_Right_CheckValue, 0)   AS CheckValue,
         IFNULL(rr.Role_Right_ApproveValue, 0) AS ApproveValue
    FROM hubtrade.right_objects o
    LEFT JOIN hubtrade.role_rights rr ON rr.Right_Object_Id = o.Right_Object_Id AND rr.Role_Id = _Id
   WHERE _RightObjectId IS NULL OR FIND_IN_SET(_RightObjectId, o.Right_Object_ParentIds) > 0
   ORDER BY o.Right_Object_PathCode;
end
$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.EditRoleRight;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`EditRoleRight`(
  IN _RoleId       INT,
  IN _RightId      INT,             -- объект права
  IN _Value        INT,             -- уровень (right_values); у действия — 0 или 30
  IN _CheckValue   TINYINT(1),      -- проверяет
  IN _ApproveValue TINYINT(1),      -- утверждает
  IN _WithNested   TINYINT(1))      -- 1 — тот же уровень всем вложенным разделам
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Право роли на объект.
--   * Уровень передаётся только вложенным разделам, действия разрешаются
--     по одному.
--   * Раздел стал недоступен — его действия тоже запрещаются.
--   * Действие можно разрешить, только если доступен его раздел.
--   * Отметки «Проверено» и «Утверждено» у роли снимаются.
-- Возвращает два набора: запись роли; права на объект и вложенные.
-- Использует: GetRoleRights
-- Используется: PermissionRepository.EditRoleRightAsync
-- ---------------------------------------------------------------------
  DECLARE v_found     INT DEFAULT 0;
  DECLARE v_is_action TINYINT(1);
  DECLARE v_parent_id INT;
  DECLARE v_enable    TINYINT(1);

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  SET _Value = IFNULL(_Value, 0), _CheckValue = IFNULL(_CheckValue, 0), _ApproveValue = IFNULL(_ApproveValue, 0);

  START TRANSACTION;

  IF NOT EXISTS (SELECT 1 FROM hubtrade.roles r WHERE r.Role_Id = _RoleId) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Роль не найдена: её уже удалили';
  END IF;

  SELECT COUNT(*), MAX(o.Right_Object_IsAction), MAX(o.Right_Object_ParentId), MAX(o.Right_Object_CheckAndApproveEnable)
    INTO v_found, v_is_action, v_parent_id, v_enable
    FROM hubtrade.right_objects o
   WHERE o.Right_Object_Id = _RightId;
  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Объект права не найден: его уже удалили';
  END IF;

  IF v_is_action = 1 AND _Value NOT IN (0, 30) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Действие можно только разрешить или запретить';
  END IF;
  IF v_is_action = 1 AND _Value > 0 AND NOT EXISTS (
       SELECT 1 FROM hubtrade.role_rights rr
        WHERE rr.Role_Id = _RoleId AND rr.Right_Object_Id = v_parent_id AND rr.Right_Values_Value > 0) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Раздел недоступен роли. Сначала дайте доступ к нему.';
  END IF;
  IF (_CheckValue = 1 OR _ApproveValue = 1) AND IFNULL(v_enable, 0) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Проверка и утверждение у этого объекта не предусмотрены';
  END IF;
  IF (_CheckValue = 1 OR _ApproveValue = 1) AND _Value = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Объект недоступен роли. Сначала дайте доступ к нему.';
  END IF;

  IF _Value = 0 THEN
    -- Объект (и вложенные разделы) вместе с действиями этих разделов
    DELETE rr
      FROM hubtrade.role_rights rr
      JOIN hubtrade.right_objects o ON o.Right_Object_Id = rr.Right_Object_Id
     WHERE rr.Role_Id = _RoleId
       AND (o.Right_Object_Id = _RightId
         OR (_WithNested = 1 AND FIND_IN_SET(_RightId, o.Right_Object_ParentIds) > 0)
         OR (o.Right_Object_IsAction = 1 AND o.Right_Object_ParentId = _RightId));
  ELSE
    INSERT INTO hubtrade.role_rights
      (Role_Id, Right_Object_Id, Right_Values_Value, Role_Right_CheckValue, Role_Right_ApproveValue)
    VALUES (_RoleId, _RightId, _Value, _CheckValue, _ApproveValue)
    ON DUPLICATE KEY UPDATE Right_Values_Value = _Value,
                            Role_Right_CheckValue = _CheckValue,
                            Role_Right_ApproveValue = _ApproveValue;

    IF _WithNested = 1 THEN
      INSERT INTO hubtrade.role_rights (Role_Id, Right_Object_Id, Right_Values_Value)
      SELECT _RoleId, o.Right_Object_Id, _Value
        FROM hubtrade.right_objects o
       WHERE o.Right_Object_IsAction = 0 AND o.Right_Object_Id <> _RightId
         AND FIND_IN_SET(_RightId, o.Right_Object_ParentIds) > 0
      ON DUPLICATE KEY UPDATE Right_Values_Value = _Value;
    END IF;
  END IF;

  UPDATE hubtrade.roles
     SET Role_Checked = 0, Role_CheckedBy = NULL, Role_Approved = 0, Role_ApprovedBy = NULL
   WHERE Role_Id = _RoleId;

  COMMIT;

  SELECT r.* FROM hubtrade.roles r WHERE r.Role_Id = _RoleId;
  CALL hubtrade.GetRoleRights(_RoleId, _RightId);
end
$$
DELIMITER ;

SET SESSION sql_mode = @old_mode;

-- ---------------------------------------------------------------------
-- Проверка
-- ---------------------------------------------------------------------
SELECT 'процедур не хватает' AS check_name, 6 - COUNT(*) AS must_be_0
  FROM information_schema.ROUTINES
 WHERE ROUTINE_SCHEMA = 'hubtrade'
   AND ROUTINE_NAME IN ('AddNewRole', 'EditRole', 'DeleteRole', 'DuplicateRole', 'GetRoleRights', 'EditRoleRight')
UNION ALL
SELECT 'действие разрешено в недоступном разделе', COUNT(*)
  FROM hubtrade.role_rights rr
  JOIN hubtrade.right_objects o ON o.Right_Object_Id = rr.Right_Object_Id AND o.Right_Object_IsAction = 1
  LEFT JOIN hubtrade.role_rights p ON p.Role_Id = rr.Role_Id AND p.Right_Object_Id = o.Right_Object_ParentId
 WHERE rr.Right_Values_Value > 0 AND IFNULL(p.Right_Values_Value, 0) = 0
UNION ALL
SELECT 'лишние роли по умолчанию', GREATEST(COUNT(*) - 1, 0)
  FROM hubtrade.roles
 WHERE Role_Default = 1;
