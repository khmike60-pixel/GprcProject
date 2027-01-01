-- =====================================================================
-- 71. Объекты прав: действие определяется по коду
-- ---------------------------------------------------------------------
-- Выполнять после 65. Меняется только hubtrade; таблиц и триггеров нет.
--   * SetParentsIds4RightObjects — при добавлении, правке и переносе объекта
--     сама ставит признак действия: код родителя, точка, имя.
--   * Признак исправляется у существующих объектов (Doc.Order_TransferIn.REJECTED).
-- Скрипт можно выполнить повторно.
-- =====================================================================
SET NAMES utf8mb4;
SET @old_mode = @@SESSION.sql_mode;
SET SESSION sql_mode = 'STRICT_TRANS_TABLES';

DROP PROCEDURE IF EXISTS hubtrade.SetParentsIds4RightObjects;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`SetParentsIds4RightObjects`(
  IN _RightObject_Id INT)      -- объект; NULL — все
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: пути в дереве прав (Right_Object_ParentIds — цепочка Id,
-- Right_Object_PathCode — цепочка наименований) у объекта и всех его
-- потомков и признак действия у всех объектов.
-- Действие — объект без вложенных, код которого: код родителя, точка, имя
-- (WhStock -> WhStock.RECALC). Его можно только разрешить или запретить,
-- поэтому «Просмотр», выданный ролям раньше, становится разрешением.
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

  -- Признак зависит и от родителя, и от вложенных: проверяем все объекты
  UPDATE hubtrade.right_objects o
    JOIN (
      SELECT c.Right_Object_Id,
             IFNULL(c.Right_Object_Code = CONCAT(p.Right_Object_Code, '.', SUBSTRING_INDEX(c.Right_Object_Code, '.', -1)), 0)
             AND NOT EXISTS (SELECT 1 FROM hubtrade.right_objects n
                              WHERE n.Right_Object_ParentId = c.Right_Object_Id) AS is_action
        FROM hubtrade.right_objects c
        LEFT JOIN hubtrade.right_objects p ON p.Right_Object_Id = c.Right_Object_ParentId
    ) a ON a.Right_Object_Id = o.Right_Object_Id
     SET o.Right_Object_IsAction = a.is_action
   WHERE o.Right_Object_IsAction <> a.is_action;

  UPDATE hubtrade.role_rights rr
    JOIN hubtrade.right_objects o ON o.Right_Object_Id = rr.Right_Object_Id AND o.Right_Object_IsAction = 1
     SET rr.Right_Values_Value = 30
   WHERE rr.Right_Values_Value > 0 AND rr.Right_Values_Value < 30;
end
$$
DELIMITER ;

CALL hubtrade.SetParentsIds4RightObjects(NULL);

SET SESSION sql_mode = @old_mode;

-- ---------------------------------------------------------------------
-- Проверка
-- ---------------------------------------------------------------------
SELECT 'действий без признака' AS check_name, COUNT(*) AS must_be_0
  FROM hubtrade.right_objects o
  JOIN hubtrade.right_objects p ON p.Right_Object_Id = o.Right_Object_ParentId
 WHERE o.Right_Object_IsAction = 0
   AND o.Right_Object_Code = CONCAT(p.Right_Object_Code, '.', SUBSTRING_INDEX(o.Right_Object_Code, '.', -1))
   AND NOT EXISTS (SELECT 1 FROM hubtrade.right_objects n WHERE n.Right_Object_ParentId = o.Right_Object_Id)
UNION ALL
SELECT 'действий с уровнем «Просмотр»', COUNT(*)
  FROM hubtrade.role_rights rr
  JOIN hubtrade.right_objects o ON o.Right_Object_Id = rr.Right_Object_Id AND o.Right_Object_IsAction = 1
 WHERE rr.Right_Values_Value NOT IN (0, 30);
