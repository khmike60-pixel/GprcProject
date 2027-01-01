DROP FUNCTION IF EXISTS hubtrade.IsDocInSubject;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`IsDocInSubject`(
  _Side             VARCHAR(3),    -- v_doc_type_objects.Side
  _BothSides        TINYINT(1),    -- 1 — подходит любая сторона (просмотр перемещения)
  _LocationId       INT,           -- склад, город, регион или страна субъекта; NULL — любой
  _OurCompanyId     INT,           -- организация субъекта; NULL — любая
  _LocationFromId   INT,           -- документ; NULL — не указано, подходит любой субъект
  _LocationToId     INT,
  _ContragentFromId INT,
  _ContragentToId   INT) RETURNS TINYINT(1)
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- 1, если документ относится к складу и организации субъекта. Место
-- документа внутри склада (города, страны) субъекта тоже подходит.
-- Используется: GetDocumentRights, WhDocumentRepository.GetListAsync
-- ---------------------------------------------------------------------
  DECLARE v_location INT;
  DECLARE v_company  INT;

  IF _LocationId IS NULL AND _OurCompanyId IS NULL THEN
    RETURN 1;
  END IF;

  IF _BothSides = 1 THEN
    RETURN hubtrade.IsPlaceInSubject(_LocationId, _OurCompanyId, _LocationFromId, _ContragentFromId)
        OR hubtrade.IsPlaceInSubject(_LocationId, _OurCompanyId, _LocationToId, _ContragentToId);
  END IF;

  SET v_location = CASE _Side WHEN 'OUT' THEN _LocationFromId WHEN 'IN' THEN _LocationToId
                              ELSE COALESCE(_LocationFromId, _LocationToId) END,
      v_company  = CASE _Side WHEN 'OUT' THEN _ContragentFromId WHEN 'IN' THEN _ContragentToId
                              ELSE COALESCE(_ContragentFromId, _ContragentToId) END;
  RETURN hubtrade.IsPlaceInSubject(_LocationId, _OurCompanyId, v_location, v_company);
end
$$
DELIMITER ;
