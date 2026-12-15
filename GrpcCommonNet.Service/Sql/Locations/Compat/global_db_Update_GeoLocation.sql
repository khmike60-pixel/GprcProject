CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Update_GeoLocation`(IN _GeoLocation_Id int, IN _GeoLocation_Name varchar(255), IN _GeoLocation_Code2 char(2), IN _GeoLocation_MCode varchar(255), IN _GeoLocation_Ids varchar(1000), IN _GeoLocation_Names varchar(5000), IN _GeoLocation_NameLat varchar(255), IN _GeoLocation_JsonCodes varchar(255), IN _GeoLocation_PhoneCode varchar(10))
BEGIN
-- Совместимость: geolocations заменена на locations. Меняет название, коды
-- и телефонный код (в location_data). _MCode, _NameLat, _Ids, _Names не используются.
  SET _GeoLocation_Name = REPLACE(_GeoLocation_Name, '%', '*');

  UPDATE global_db.locations l
     SET l.location_name = _GeoLocation_Name,
         l.location_data = JSON_SET(
                             JSON_MERGE_PATCH(IFNULL(l.location_data, JSON_OBJECT()),
                                              IF(TRIM(IFNULL(_GeoLocation_JsonCodes, '')) = '', JSON_OBJECT(), CAST(_GeoLocation_JsonCodes AS JSON))),
                             '$.Code2', _GeoLocation_Code2,
                             '$.PhoneCode', _GeoLocation_PhoneCode)
   WHERE l.location_id = _GeoLocation_Id
     AND l.location_type < 2;

  CALL global_db.Location__RebuildPaths(_GeoLocation_Id);

  SELECT _GeoLocation_Id;
END
