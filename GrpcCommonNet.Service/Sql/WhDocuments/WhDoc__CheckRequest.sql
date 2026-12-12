CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDoc__CheckRequest`(IN p_request_id INT)
begin
-- ---------------------------------------------------------------------
-- Служебная: проверяет, что документ p_request_id существует и является
-- заявкой (код типа начинается с 'Request_'). NULL — заявки нет, проверка
-- не нужна.
-- Используется: WhDoc_Create, WhDoc_Update
-- ---------------------------------------------------------------------
  IF p_request_id IS NOT NULL AND NOT EXISTS (
       SELECT 1
         FROM cwatis.wh_documents r
         JOIN cwatis.documenttypes t ON t.DocumentType_Id = r.DocumentType_Id
        WHERE r.WhDocument_Id = p_request_id
          AND t.DocumentType_Code LIKE 'Request\_%') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ, указанный как заявка, не найден или не является заявкой';
  END IF;
END
