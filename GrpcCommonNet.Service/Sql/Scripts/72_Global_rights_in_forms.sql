-- =====================================================================
-- 72. Глобальные права в формах HubTrade
-- ---------------------------------------------------------------------
-- Выполнять после 71. Меняется только hubtrade; таблиц, данных и триггеров
-- нет, global_db только читается.
--   * GetUserRights — вместе с уровнем возвращает «Проверяет» и «Утверждает».
--   * CheckRightObjectCode — код локального объекта не совпадает с глобальным.
--   * AddRightObject, EditRightObject — проверяют это при добавлении и правке.
-- Скрипт можно выполнить повторно.
-- =====================================================================
SET NAMES utf8mb4;
SET @old_mode = @@SESSION.sql_mode;
SET SESSION sql_mode = 'STRICT_TRANS_TABLES';

DROP PROCEDURE IF EXISTS hubtrade.CheckRightObjectCode;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`CheckRightObjectCode`(
  IN _Code VARCHAR(100))
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: код локального объекта прав не должен совпадать с глобальным,
-- иначе локальный перекрыл бы его.
-- Используется: AddRightObject, EditRightObject
-- ---------------------------------------------------------------------
  IF EXISTS (SELECT 1 FROM global_db.right_objects g
              WHERE CONVERT(g.Right_Object_Code USING utf8mb4) COLLATE utf8mb4_0900_ai_ci = _Code) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Объект с таким кодом есть в глобальных правах. Укажите другой код.';
  END IF;
end
$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.AddRightObject;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`AddRightObject`(
  IN _ParentId INT,           -- 0 — верхний уровень
  IN _Name     VARCHAR(1000),
  IN _Code     VARCHAR(100))
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Добавляет локальный объект прав. Возвращает его запись.
-- Использует: CheckRightObjectCode, SetParentsIds4RightObjects
-- Используется: PermissionRepository.AddRightObjectAsync
-- ---------------------------------------------------------------------
  DECLARE v_id INT;

  CALL hubtrade.CheckRightObjectCode(_Code);

  INSERT INTO hubtrade.right_objects
     SET Right_Object_ParentId = _ParentId,
         Right_Object_Name = _Name,
         Right_Object_Code = _Code;
  SET v_id = LAST_INSERT_ID();

  CALL hubtrade.SetParentsIds4RightObjects(v_id);

  SELECT * FROM hubtrade.right_objects WHERE Right_Object_Id = v_id;
end
$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.EditRightObject;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`EditRightObject`(
  IN _Id                    INT,
  IN _ParentId              INT,
  IN _Name                  VARCHAR(500),
  IN _Code                  VARCHAR(100),
  IN _CheckAndApproveEnable TINYINT(1))
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Меняет локальный объект прав.
-- Использует: CheckRightObjectCode, SetParentsIds4RightObjects
-- Используется: PermissionRepository.EditRightObjectAsync
-- ---------------------------------------------------------------------
  CALL hubtrade.CheckRightObjectCode(_Code);

  UPDATE hubtrade.right_objects
     SET Right_Object_ParentId = _ParentId,
         Right_Object_Name = _Name,
         Right_Object_Code = _Code,
         Right_Object_CheckAndApproveEnable = _CheckAndApproveEnable
   WHERE Right_Object_Id = _Id;

  CALL hubtrade.SetParentsIds4RightObjects(_Id);
end
$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.GetUserRights;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`GetUserRights`(
  IN _UserId INT,
  -- коды объектов прав: ["WhStock", "Doc.Request_Input", "Banks"]
  IN _Codes  JSON)
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Права пользователя на объекты: наибольшее по всем его ролям. Для форм,
-- списков и меню; права на конкретный документ — GetDocumentRights.
-- Объект ищется в локальных правах (у типа документа — и ближайший родитель),
-- затем в глобальных; администратор — свой в каждом наборе.
-- CanCheck, CanApprove — «Проверяет» и «Утверждает».
-- Не описан нигде — не ограничен (30, 1, 1).
-- Используется: PermissionRepository.GetUserRightsAsync
-- ---------------------------------------------------------------------
  WITH codes AS (
    SELECT DISTINCT j.code
      FROM JSON_TABLE(_Codes, '$[*]' COLUMNS (code VARCHAR(100) CHARACTER SET utf8mb4 PATH '$')) j
  ), objects AS (
    SELECT c.code,
           COALESCE((SELECT o.Right_Object_Id FROM hubtrade.right_objects o
                      WHERE o.Right_Object_Code = c.code LIMIT 1),
                    (SELECT t.Right_Object_Id FROM hubtrade.v_doc_type_objects t
                      WHERE CONCAT('Doc.', t.DocumentType_Code) = c.code LIMIT 1)) AS local_id,
           (SELECT g.Right_Object_Id FROM global_db.right_objects g
             WHERE CONVERT(g.Right_Object_Code USING utf8mb4) COLLATE utf8mb4_0900_ai_ci = c.code LIMIT 1) AS global_id
      FROM codes c
  ), rights AS (
    SELECT o.code, a.is_admin,
           IF(a.is_admin = 1, 30, IFNULL(MAX(rr.Right_Values_Value), 0)) AS Right_Value,
           IF(a.is_admin = 1, IFNULL(MAX(ro.Right_Object_CheckAndApproveEnable), 0), IFNULL(MAX(rr.Role_Right_CheckValue), 0)) AS CanCheck,
           IF(a.is_admin = 1, IFNULL(MAX(ro.Right_Object_CheckAndApproveEnable), 0), IFNULL(MAX(rr.Role_Right_ApproveValue), 0)) AS CanApprove
      FROM objects o
      JOIN hubtrade.right_objects ro ON ro.Right_Object_Id = o.local_id
      JOIN (SELECT EXISTS (SELECT 1 FROM hubtrade.right_subjects s
                            WHERE s.Subject_UserId = _UserId AND s.Subject_IsAdmin = 1) AS is_admin) a
      LEFT JOIN (hubtrade.right_subjects s
                 JOIN hubtrade.subject_roles sr ON sr.Right_Subject_Id = s.Subject_Id
                 JOIN hubtrade.role_rights rr ON rr.Role_Id = sr.Role_Id)
             ON s.Subject_UserId = _UserId AND rr.Right_Object_Id = o.local_id
     GROUP BY o.code, a.is_admin
    UNION ALL
    SELECT o.code, a.is_admin,
           IF(a.is_admin = 1, 30, IFNULL(MAX(rr.Right_Values_Value), 0)) AS Right_Value,
           IF(a.is_admin = 1, IFNULL(MAX(ro.Right_Object_CheckAndApproveEnable), 0), IFNULL(MAX(rr.Role_Right_CheckValue), 0)) AS CanCheck,
           IF(a.is_admin = 1, IFNULL(MAX(ro.Right_Object_CheckAndApproveEnable), 0), IFNULL(MAX(rr.Role_Right_ApproveValue), 0)) AS CanApprove
      FROM objects o
      JOIN global_db.right_objects ro ON ro.Right_Object_Id = o.global_id
      JOIN (SELECT EXISTS (SELECT 1 FROM global_db.right_subjects s
                            WHERE s.Subject_UserId = _UserId AND s.Subject_IsAdmin = 1) AS is_admin) a
      LEFT JOIN (global_db.right_subjects s
                 JOIN global_db.subject_roles sr ON sr.Right_Subject_Id = s.Subject_Id
                 JOIN global_db.role_rights rr ON rr.Role_Id = sr.Role_Id)
             ON s.Subject_UserId = _UserId AND rr.Right_Object_Id = o.global_id
     WHERE o.local_id IS NULL
     GROUP BY o.code, a.is_admin
  )
  SELECT o.code AS Code,
         IFNULL(r.Right_Value, 30) AS Right_Value,
         IFNULL(r.CanCheck, 1)     AS CanCheck,
         IFNULL(r.CanApprove, 1)   AS CanApprove
    FROM objects o
    LEFT JOIN rights r ON r.code = o.code;
end
$$
DELIMITER ;

SET SESSION sql_mode = @old_mode;

-- ---------------------------------------------------------------------
-- Проверка
-- ---------------------------------------------------------------------
SELECT 'процедур не хватает' AS check_name, 4 - COUNT(*) AS must_be_0
  FROM information_schema.ROUTINES
 WHERE ROUTINE_SCHEMA = 'hubtrade'
   AND ROUTINE_NAME IN ('GetUserRights', 'CheckRightObjectCode', 'AddRightObject', 'EditRightObject')
UNION ALL
SELECT 'кодов, которые есть и в локальных, и в глобальных правах', COUNT(*)
  FROM hubtrade.right_objects o
  JOIN global_db.right_objects g ON CONVERT(g.Right_Object_Code USING utf8mb4) COLLATE utf8mb4_0900_ai_ci = o.Right_Object_Code;
