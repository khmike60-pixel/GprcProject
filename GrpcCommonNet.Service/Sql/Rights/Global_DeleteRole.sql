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
