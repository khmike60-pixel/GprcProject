CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`WhDoc__IsReserved`(
  p_doc_id   INT,
  p_datetime DATETIME) RETURNS tinyint(1)
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: 1, если документ держит товар занятым на складе-отправителе на
-- момент p_datetime. Правила — в WhDoc__ReservePeriod.
-- Используется: WhStock__Reserved, WhStock_Get, WhStock_Operations
-- ---------------------------------------------------------------------
  DECLARE v_period VARCHAR(40) DEFAULT hubtrade.WhDoc__ReservePeriod(p_doc_id);
  DECLARE v_moment VARCHAR(19) DEFAULT DATE_FORMAT(p_datetime, '%Y-%m-%d %H:%i:%s');

  RETURN v_period IS NOT NULL
     AND SUBSTRING_INDEX(v_period, ',', 1) <= v_moment
     AND (SUBSTRING_INDEX(v_period, ',', -1) = '' OR SUBSTRING_INDEX(v_period, ',', -1) > v_moment);
END