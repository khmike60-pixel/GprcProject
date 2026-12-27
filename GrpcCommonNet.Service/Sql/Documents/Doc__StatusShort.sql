CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`Doc__StatusShort`(p_view_id INT, p_status_id INT) RETURNS varchar(20)
    READS SQL DATA
begin
-- Краткое название статуса в представлении: своё у представления, иначе — статуса типа.
  RETURN IFNULL((SELECT n.Status_Short FROM hubtrade.doc_view_status_names n
                  WHERE n.View_Type_Id = p_view_id AND n.DocumentStatus_Id = p_status_id),
                (SELECT s.DocumentStatus_Short FROM hubtrade.documentstatuses s
                  WHERE s.DocumentStatus_Id = p_status_id));
END