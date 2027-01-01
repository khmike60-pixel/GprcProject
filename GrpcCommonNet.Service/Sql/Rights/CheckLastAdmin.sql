CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`CheckLastAdmin`()
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: должен остаться хотя бы один незаблокированный администратор
-- «любой склад, любая организация», иначе права будет некому настроить.
-- Используется: SaveSubject, DeleteSubject
-- ---------------------------------------------------------------------
  IF NOT EXISTS (
       SELECT 1
         FROM hubtrade.right_subjects s
         JOIN refers.m_user u ON u.UserId = s.Subject_UserId AND IFNULL(u.IsBlockUser, 0) = 0
        WHERE s.Subject_IsAdmin = 1 AND s.Location_Id IS NULL AND s.OurCompany_Id IS NULL) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Это последний администратор без ограничений. Сначала назначьте другого.';
  END IF;
end
