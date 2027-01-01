CREATE DEFINER=`bookkeep`@`%` FUNCTION `global_db`.`Contragent_GetValue`(
  p_data JSON,             -- данные контрагента
  p_key  VARCHAR(50))      -- имя поля
    RETURNS TEXT CHARSET utf8mb4
    DETERMINISTIC NO SQL
begin
-- ---------------------------------------------------------------------
-- Служебная: значение поля из данных контрагента. Поля нет, оно null или
-- пустая строка — NULL.
-- Используется: Contragent_Create, Contragent_Update, Contragent_Check,
-- Contragent_Apply
-- ---------------------------------------------------------------------
  DECLARE v_value JSON DEFAULT JSON_EXTRACT(p_data, CONCAT('$.', p_key));

  IF v_value IS NULL OR JSON_TYPE(v_value) = 'NULL' THEN
    RETURN NULL;
  END IF;
  RETURN NULLIF(TRIM(JSON_UNQUOTE(v_value)), '');
END
