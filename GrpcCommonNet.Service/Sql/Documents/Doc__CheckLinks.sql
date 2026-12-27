CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Doc__CheckLinks`(
  IN p_doc_id      INT,       -- сам документ (NULL — новый)
  IN p_contract_id INT,       -- NULL — не проверяется
  IN p_basis_id    INT)       -- NULL — не проверяется
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: проверка ссылок документа.
--   * Контракт — документ реестра, тип которого допускает привязку
--     (documenttypes.IsContract = 1).
--   * Основание — документ реестра; не сам документ.
-- Используется: Doc__Register, Doc__Update
-- ---------------------------------------------------------------------
  IF p_contract_id IS NOT NULL THEN
    IF p_contract_id <=> p_doc_id THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не может ссылаться на себя как на контракт';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM hubtrade.doc_registry r
                     JOIN hubtrade.documenttypes t ON t.DocumentType_Id = r.DocumentType_Id
                    WHERE r.Doc_Id = p_contract_id AND t.IsContract = 1) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Указанный контракт не найден или к документам его типа нельзя привязывать другие документы';
    END IF;
  END IF;
  IF p_basis_id IS NOT NULL THEN
    IF p_basis_id <=> p_doc_id THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не может быть основанием самого себя';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM hubtrade.doc_registry r WHERE r.Doc_Id = p_basis_id) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ-основание не найден';
    END IF;
  END IF;
END