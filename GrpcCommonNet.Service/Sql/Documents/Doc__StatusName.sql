CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`Doc__StatusName`(p_view_id INT, p_status_id INT) RETURNS varchar(100)
    READS SQL DATA
begin
-- Название статуса в представлении: своё у представления, иначе — статуса типа.
  RETURN IFNULL((SELECT n.Status_Name FROM hubtrade.doc_view_status_names n
                  WHERE n.View_Type_Id = p_view_id AND n.DocumentStatus_Id = p_status_id),
                (SELECT s.DocumentStatus_Name FROM hubtrade.documentstatuses s
                  WHERE s.DocumentStatus_Id = p_status_id));
END