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
