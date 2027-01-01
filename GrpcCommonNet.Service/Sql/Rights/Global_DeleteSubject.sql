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
