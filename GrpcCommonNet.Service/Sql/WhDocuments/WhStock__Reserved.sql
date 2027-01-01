CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`WhStock__Reserved`(
  p_warehouse_id INT,
  p_good_id      INT,
  p_exclude_ids  VARCHAR(100)) RETURNS decimal(20,2)
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: занятое количество товара на складе сейчас — строки документов,
-- которые держат товар (WhDoc__IsReserved): брони и непринятые отгрузки на
-- другой склад.
--   p_exclude_ids — Id документов через запятую, которые не учитывать
--   (сам документ и его бронь); NULL — учитывать все.
-- Используется: WhDoc_CheckExecute
-- ---------------------------------------------------------------------
  DECLARE v_now DATETIME DEFAULT NOW();

  RETURN (
    SELECT IFNULL(SUM(l.WhDocLine_Qty), 0)
      FROM hubtrade.wh_document_lines l
      JOIN hubtrade.doc_registry r ON r.Doc_Id = l.WhDocument_Id
      JOIN hubtrade.wh_documents d ON d.WhDocument_Id = r.Doc_Id
      JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
     WHERE l.MGoodGroupId = p_good_id
       AND r.LocationFrom_Id = p_warehouse_id
       AND FIND_IN_SET(r.Doc_Id, IFNULL(p_exclude_ids, '')) = 0
       AND s.DocumentStatus_Code IN ('EXECUTED', 'CONFIRMED', 'INPROCESS')
       AND hubtrade.WhDoc__IsReserved(r.Doc_Id, v_now) = 1);
END