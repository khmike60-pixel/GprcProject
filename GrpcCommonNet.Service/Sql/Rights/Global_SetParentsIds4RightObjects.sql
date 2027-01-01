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
