DROP PROCEDURE IF EXISTS hubtrade.Global_EditRole;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Global_EditRole`(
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
    FROM global_db.roles r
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
    UPDATE global_db.roles SET Role_Default = 0 WHERE Role_Default = 1 AND Role_Id <> _Id;
  END IF;

  UPDATE global_db.roles r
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

  SELECT r.* FROM global_db.roles r WHERE r.Role_Id = _Id;
end
$$
DELIMITER ;
