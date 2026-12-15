CREATE DEFINER=`bookkeep`@`%` FUNCTION `cwatis`.`SubjectGeolocationGet`() RETURNS varchar(255)
    READS SQL DATA
begin
-- Город организации: первое место (не страна), название которого начинается с '*'.
-- Источник — global_db.locations.
  declare _Result varchar(255);

  select TRIM(LEADING '*' FROM l.location_name) into _Result
    from global_db.locations l
   where l.location_name LIKE '*%'
     and l.location_type <> 0
   order by l.location_id
   limit 1;

  return _Result;
end
