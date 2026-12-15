CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`CountryCurrencies_Get`()
BEGIN
-- Валюты стран. Название страны — из global_db.locations.
  SELECT rfr.id AS Id,
         CONCAT(rfr.comment, ' / ', l.location_name) AS Name
    FROM global_db.rfr_country_currency rfr
    LEFT JOIN global_db.locations l ON l.location_id = rfr.ID_M_GEOCOUNTRY
   ORDER BY Name;
END
