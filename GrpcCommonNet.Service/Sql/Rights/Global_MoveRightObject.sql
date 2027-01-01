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
