CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Contract__OnStatus`(
  IN p_doc_id      INT,
  IN p_type_id     INT,
  IN p_from_status INT,
  IN p_to_status   INT,
  IN p_date        DATETIME,
  IN p_reason      TEXT,
  IN p_is_revert   TINYINT,
  IN p_user_id     INT,
  IN p_user_by     VARCHAR(50))
begin
-- Обработчик смены статуса контракта. Пока действий нет.
-- Используется: Doc__OnStatus
  DO 0;
END