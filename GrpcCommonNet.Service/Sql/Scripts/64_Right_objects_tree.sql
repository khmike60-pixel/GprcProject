-- =====================================================================
-- 64. Объекты локальных прав: перенос и пути в дереве, проверка ролей
-- ---------------------------------------------------------------------
-- Выполнять после 63. Меняется только hubtrade; таблиц и триггеров нет.
--   * SetParentsIds4RightObjects — пути пересчитываются и у потомков.
--   * MoveRightObject — пересчитывает пути, не даёт перенести объект в
--     самого себя или в свой вложенный объект.
--   * IsRightObjectHasForeignKey — запись «Недоступен» у роли удалению
--     объекта не мешает.
-- Скрипт можно выполнить повторно.
-- =====================================================================
SET NAMES utf8mb4;
SET @old_mode = @@SESSION.sql_mode;
SET SESSION sql_mode = 'STRICT_TRANS_TABLES';

DROP PROCEDURE IF EXISTS hubtrade.SetParentsIds4RightObjects;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`SetParentsIds4RightObjects`(
  IN _RightObject_Id INT)      -- объект права; NULL — всё дерево
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: пути в дереве прав (Right_Object_ParentIds — цепочка Id,
-- Right_Object_PathCode — цепочка наименований) у объекта и всех его
-- потомков.
-- Используется: AddRightObject, EditRightObject, MoveRightObject
-- ---------------------------------------------------------------------
  UPDATE hubtrade.right_objects o
    JOIN (
      WITH RECURSIVE tree AS (
        SELECT r.Right_Object_Id,
               CAST(r.Right_Object_Id AS CHAR(1000)) AS ids,
               CAST(CONCAT(IFNULL(r.Right_Object_Name, ''), '   /  ') AS CHAR(4000)) AS path
          FROM hubtrade.right_objects r
         WHERE IFNULL(r.Right_Object_ParentId, 0) = 0
        UNION ALL
        SELECT c.Right_Object_Id,
               CONCAT(t.ids, ',', c.Right_Object_Id),
               CONCAT(t.path, ' ', IFNULL(c.Right_Object_Name, ''), '   /  ')
          FROM tree t
          JOIN hubtrade.right_objects c ON c.Right_Object_ParentId = t.Right_Object_Id
      )
      SELECT Right_Object_Id, ids, path FROM tree
    ) t ON t.Right_Object_Id = o.Right_Object_Id
     SET o.Right_Object_ParentIds = t.ids,
         o.Right_Object_PathCode = t.path
   WHERE _RightObject_Id IS NULL OR FIND_IN_SET(_RightObject_Id, t.ids) > 0;
end
$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.MoveRightObject;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`MoveRightObject`(
  IN _Id       INT,      -- переносимый объект права
  IN _ParentId INT)      -- новый родитель; 0 — корень
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Переносит объект права вместе с потомками. В себя и в своего потомка
-- перенести нельзя.
-- Использует: SetParentsIds4RightObjects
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
      FROM hubtrade.right_objects o
     WHERE o.Right_Object_Id = _ParentId;
    IF v_parent_ids IS NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Новый родитель не найден';
    END IF;
    IF FIND_IN_SET(_Id, v_parent_ids) > 0 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Объект нельзя перенести в себя или в свой вложенный объект';
    END IF;
  END IF;

  UPDATE hubtrade.right_objects
     SET Right_Object_ParentId = IFNULL(_ParentId, 0)
   WHERE Right_Object_Id = _Id;

  CALL hubtrade.SetParentsIds4RightObjects(_Id);

  COMMIT;
end
$$
DELIMITER ;

DROP FUNCTION IF EXISTS hubtrade.IsRightObjectHasForeignKey;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`IsRightObjectHasForeignKey`(
  _Id INT)      -- объект права
    RETURNS TINYINT(1)
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- 1 — объект права есть хотя бы у одной роли. Запись «Недоступен» без
-- проверки и утверждения правом не считается.
-- Используется: PermissionRepository.DeleteRightObjectAsync
-- ---------------------------------------------------------------------
  RETURN EXISTS (
    SELECT 1
      FROM hubtrade.role_rights r
     WHERE r.Right_Object_Id = _Id
       AND (r.Right_Values_Value > 0 OR r.Role_Right_CheckValue = 1 OR r.Role_Right_ApproveValue = 1));
end
$$
DELIMITER ;

CALL hubtrade.SetParentsIds4RightObjects(NULL);

SET SESSION sql_mode = @old_mode;

-- ---------------------------------------------------------------------
-- Проверка
-- ---------------------------------------------------------------------
SELECT 'процедур и функций не хватает' AS check_name, 3 - COUNT(*) AS must_be_0
  FROM information_schema.ROUTINES
 WHERE ROUTINE_SCHEMA = 'hubtrade'
   AND ROUTINE_NAME IN ('SetParentsIds4RightObjects', 'MoveRightObject', 'IsRightObjectHasForeignKey')
UNION ALL
SELECT 'путь не совпадает с родителем', COUNT(*)
  FROM hubtrade.right_objects o
  LEFT JOIN hubtrade.right_objects p ON p.Right_Object_Id = o.Right_Object_ParentId
 WHERE NOT (o.Right_Object_ParentIds <=> CONCAT_WS(',', p.Right_Object_ParentIds, o.Right_Object_Id));
