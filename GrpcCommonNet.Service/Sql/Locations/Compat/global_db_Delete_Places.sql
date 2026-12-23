CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Delete_Places`(IN _Place_Id int)
BEGIN
-- Совместимость: places заменена на locations (склады и места хранения, тип 2 и 3). Ссылки на удаляемое
-- место переводятся на родительское место (если родитель — город, ссылка
-- снимается), затем место удаляется. Одна транзакция.
  DECLARE result   INT DEFAULT 0;
  DECLARE v_parent INT DEFAULT NULL;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  SELECT IF(p.location_type IN (2, 3), p.location_id, NULL) INTO v_parent
    FROM global_db.locations l
    LEFT JOIN global_db.locations p ON p.location_id = l.location_ParentId
   WHERE l.location_id = _Place_Id
     AND l.location_type IN (2, 3);

  START TRANSACTION;
  CALL global_db.UpdatePlacesForeignKeys(v_parent, _Place_Id);

  DELETE FROM global_db.locations
   WHERE location_id = _Place_Id
     AND location_type IN (2, 3);
  SET result = IF(ROW_COUNT() > 0, 1, 0);

  IF result = 0 THEN
    ROLLBACK;
  ELSE
    COMMIT;
  END IF;

  SELECT result AS IsDeleted;
END
