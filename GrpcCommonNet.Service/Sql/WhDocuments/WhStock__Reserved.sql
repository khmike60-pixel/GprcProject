CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`WhStock__Reserved`(
  p_warehouse_id INT,
  p_good_id      INT,
  p_exclude_ids  VARCHAR(100)) RETURNS decimal(20,2)
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: занятое количество товара на складе сейчас — сумма
-- Reserve_Qty операций не позже текущего момента (брони и непринятые
-- отгрузки на другой склад; операции пишет WhDoc__Post).
--   p_exclude_ids — Id документов через запятую, которые не учитывать
--   (сам документ и его бронь); NULL — учитывать все.
-- Используется: WhDoc_CheckExecute
-- ---------------------------------------------------------------------
  RETURN (
    SELECT IFNULL(SUM(o.Reserve_Qty), 0)
      FROM hubtrade.wh_operations o
     WHERE o.Location_Id = p_warehouse_id
       AND o.MGoodGroupId = p_good_id
       AND o.Operation_DateTime <= NOW()
       AND o.Reserve_Qty <> 0
       AND FIND_IN_SET(o.Doc_Id, IFNULL(p_exclude_ids, '')) = 0);
END