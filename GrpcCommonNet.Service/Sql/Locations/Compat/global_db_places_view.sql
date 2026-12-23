-- Совместимость: places заменена на locations. Склады и места хранения (тип 2 и 3);
-- Place_ParentId — родительский склад или место (у склада — NULL),
-- Place_GeoLocationId — ближайший город или страна.
CREATE OR REPLACE ALGORITHM=UNDEFINED DEFINER=`bookkeep`@`%` SQL SECURITY DEFINER VIEW `global_db`.`places` AS
SELECT l.location_id AS Place_Id,
       IF(p.location_type IN (2, 3), l.location_ParentId, NULL) AS Place_ParentId,
       l.location_name AS Place_Name,
       IF(g.location_id IS NULL, l.location_ids, SUBSTR(l.location_ids, CHAR_LENGTH(g.location_ids) + 2)) AS Place_Ids,
       IF(g.location_id IS NULL, l.location_names, SUBSTR(l.location_names, CHAR_LENGTH(g.location_names) + 4)) AS Place_Names,
       g.location_id AS Place_GeoLocationId,
       0 AS Place_Lock
  FROM global_db.locations l
  LEFT JOIN global_db.locations p ON p.location_id = l.location_ParentId
  LEFT JOIN global_db.locations g
         ON g.location_id = (SELECT a.location_id
                               FROM global_db.locations a
                              WHERE a.location_type < 2
                                AND FIND_IN_SET(a.location_id, l.location_ids) > 0
                              ORDER BY CHAR_LENGTH(a.location_ids) DESC
                              LIMIT 1)
 WHERE l.location_type IN (2, 3)
