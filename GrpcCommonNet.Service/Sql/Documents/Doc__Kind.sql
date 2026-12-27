CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`Doc__Kind`(p_type_id INT) RETURNS varchar(20)
    READS SQL DATA
begin
-- Вид документа типа (document_kinds); NULL — папка / тип не найден.
  RETURN (SELECT t.Doc_Kind FROM hubtrade.documenttypes t WHERE t.DocumentType_Id = p_type_id);
END