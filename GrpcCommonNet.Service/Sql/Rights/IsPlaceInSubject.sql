DROP FUNCTION IF EXISTS hubtrade.IsPlaceInSubject;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`IsPlaceInSubject`(
  _LocationId    INT,      -- склад, город, регион или страна субъекта; NULL — любой
  _OurCompanyId  INT,      -- организация субъекта; NULL — любая
  _DocLocationId INT,      -- место одной стороны документа; NULL — не указано
  _DocCompanyId  INT) RETURNS TINYINT(1)
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- 1, если место и организация одной стороны документа входят в субъект.
-- Не указанное в документе подходит любому субъекту.
-- Используется: IsDocInSubject
-- ---------------------------------------------------------------------
  IF _OurCompanyId IS NOT NULL AND _DocCompanyId IS NOT NULL AND _OurCompanyId <> _DocCompanyId THEN
    RETURN 0;
  END IF;
  IF _LocationId IS NULL OR _DocLocationId IS NULL OR _LocationId = _DocLocationId THEN
    RETURN 1;
  END IF;
  RETURN EXISTS (SELECT 1 FROM global_db.locations l
                  WHERE l.location_id = _DocLocationId AND FIND_IN_SET(_LocationId, l.location_ids) > 0);
end
$$
DELIMITER ;
