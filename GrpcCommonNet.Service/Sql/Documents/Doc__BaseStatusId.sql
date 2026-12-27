CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`Doc__BaseStatusId`(p_type_id INT, p_code VARCHAR(30)) RETURNS int
    READS SQL DATA
begin
-- Базовый статус типа p_type_id категории p_code (для представления — его основного типа).
  RETURN (SELECT s.DocumentStatus_Id
            FROM hubtrade.documenttypes t
            JOIN hubtrade.documentstatuses s
              ON s.DocumentType_id = IFNULL(t.Base_Type_Id, t.DocumentType_Id)
             AND s.Is_Base = 1 AND s.DocumentStatus_Code = p_code
           WHERE t.DocumentType_Id = p_type_id);
END