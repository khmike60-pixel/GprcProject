CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Doc_RevertStatus`(
  IN p_doc_id          INT,
  IN p_expected_status INT,
  IN p_user_id         INT,
  IN p_user_by         VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Откат последнего перехода статуса документа (кнопка «Откатить статус»;
-- право на кнопку проверяет клиент).
--   * p_expected_status — статус, который видел пользователь; другой — ошибка.
--   * Документ в статусе категории DRAFT не откатывается.
--   * Документ возвращается в статус «из» последней записи истории с датой
--     предыдущей записи; запись истории удаляется.
--   * Связанные документы (Basis_Id в обе стороны), изменённые той же
--     операцией (системная запись, не дальше 2 секунд):
--       - переход — откатывается так же;
--       - создание документа — документ удаляется.
--     Связанный документ, ушедший дальше, запрещает откат.
--   * Обработчик вида документа вызывается для самого документа с
--     признаком «откат» (ордер при возврате в DRAFT удаляется).
--   * Операции связанных складских документов приводятся в соответствие с
--     их статусом (WhDoc__Post), самого документа — в обработчике.
--   * Своей транзакции нет.
-- Результат: изменённые документы — Doc_Id, Action ('U' — изменён,
-- 'D' — удалён); первая строка — сам документ.
-- Используется: WhDocumentRepository.RevertStatusAsync, ContractRepository.RevertStatusAsync
-- ---------------------------------------------------------------------
  DECLARE v_cur      INT;
  DECLARE v_code     VARCHAR(30);
  DECLARE v_basis    INT;
  DECLARE v_hid      INT;
  DECLARE v_from     INT;
  DECLARE v_at       DATETIME;
  DECLARE v_sys      TINYINT;
  DECLARE v_new_date DATETIME;
  DECLARE v_done     INT DEFAULT 0;
  DECLARE l_id       INT;
  DECLARE l_number   VARCHAR(255);
  DECLARE l_hid      INT;
  DECLARE l_from     INT;
  DECLARE l_at       DATETIME;
  DECLARE l_sys      TINYINT;
  DECLARE v_link     INT;
  DECLARE cur CURSOR FOR
    SELECT l.Doc_Id, l.Doc_Number, h.History_Id, h.From_Status_Id, h.create_at, h.Is_System
      FROM hubtrade.doc_registry l
      JOIN hubtrade.document_status_history h
        ON h.History_Id = (SELECT MAX(x.History_Id) FROM hubtrade.document_status_history x WHERE x.Doc_Id = l.Doc_Id)
     WHERE l.Doc_Id <> p_doc_id
       AND (l.Basis_Id = p_doc_id OR l.Doc_Id = v_basis);
  DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = 1;

  SELECT r.DocumentStatus_Id, s.DocumentStatus_Code, r.Basis_Id INTO v_cur, v_code, v_basis
    FROM hubtrade.doc_registry r
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
   WHERE r.Doc_Id = p_doc_id
     FOR UPDATE;
  SET v_done = 0;
  IF v_cur IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;
  IF NOT (v_cur <=> p_expected_status) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Статус документа уже изменён: обновите документ';
  END IF;
  IF v_code = 'DRAFT' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ в черновике: откат невозможен, подтвердите документ заново';
  END IF;

  SELECT h.History_Id, h.From_Status_Id, h.create_at, h.Is_System INTO v_hid, v_from, v_at, v_sys
    FROM hubtrade.document_status_history h
   WHERE h.Doc_Id = p_doc_id
   ORDER BY h.History_Id DESC
   LIMIT 1;
  SET v_done = 0;
  IF v_hid IS NULL OR v_from IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'У документа нет перехода, который можно откатить';
  END IF;

  DROP TEMPORARY TABLE IF EXISTS tmp_doc_revert;
  CREATE TEMPORARY TABLE tmp_doc_revert (
    Doc_Id INT NOT NULL, Action CHAR(1) NOT NULL, History_Id INT NULL, From_Status_Id INT NULL);
  INSERT INTO tmp_doc_revert VALUES (p_doc_id, 'U', v_hid, v_from);

  OPEN cur;
  read_loop: LOOP
    FETCH cur INTO l_id, l_number, l_hid, l_from, l_at, l_sys;
    IF v_done = 1 THEN LEAVE read_loop; END IF;
    IF (l_sys = 1 OR v_sys = 1) AND ABS(TIMESTAMPDIFF(SECOND, l_at, v_at)) <= 2 THEN
      INSERT INTO tmp_doc_revert VALUES (l_id, IF(l_from IS NULL, 'D', 'U'), l_hid, l_from);
    ELSEIF l_hid > v_hid THEN
      CLOSE cur;
      SET @doc_revert_msg = LEFT(CONCAT('Связанный документ № ', IFNULL(l_number, l_id),
                                        ' изменён позже. Сначала откатите статус в нём'), 128);
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @doc_revert_msg;
    END IF;
  END LOOP;
  CLOSE cur;

  -- документы, созданные этой операцией (триггер удаления строк — в обход)
  SET @ht_installer = 1;
  DELETE r FROM hubtrade.doc_registry r
    JOIN tmp_doc_revert t ON t.Doc_Id = r.Doc_Id AND t.Action = 'D';
  SET @ht_installer = NULL;

  -- переходы: удалить запись истории, статус — «из», дата — предыдущей записи
  DELETE h FROM hubtrade.document_status_history h
    JOIN tmp_doc_revert t ON t.History_Id = h.History_Id AND t.Action = 'U';

  UPDATE hubtrade.doc_registry r
    JOIN tmp_doc_revert t ON t.Doc_Id = r.Doc_Id AND t.Action = 'U'
     SET r.DocumentStatus_Id = t.From_Status_Id,
         r.Status_Date       = (SELECT h.Status_Date FROM hubtrade.document_status_history h
                                 WHERE h.Doc_Id = r.Doc_Id ORDER BY h.History_Id DESC LIMIT 1),
         r.update_at         = NOW(),
         r.update_by         = p_user_by,
         r.update_userid     = NULLIF(p_user_id, 0);

  -- связанные документы, вернувшиеся в черновик, — без представлений
  DELETE v FROM hubtrade.doc_views v
    JOIN tmp_doc_revert t ON t.Doc_Id = v.Doc_Id AND t.Action = 'U' AND t.Doc_Id <> p_doc_id
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = t.From_Status_Id
   WHERE s.DocumentStatus_Code = 'DRAFT';

  -- операции связанных документов — по их новому статусу
  SELECT MIN(t.Doc_Id) INTO v_link FROM tmp_doc_revert t WHERE t.Action = 'U' AND t.Doc_Id <> p_doc_id;
  WHILE v_link IS NOT NULL DO
    CALL hubtrade.WhDoc__Post(v_link, 0, p_user_id, p_user_by);
    SELECT MIN(t.Doc_Id) INTO v_link FROM tmp_doc_revert t
     WHERE t.Action = 'U' AND t.Doc_Id <> p_doc_id AND t.Doc_Id > v_link;
  END WHILE;

  SELECT r.Status_Date INTO v_new_date FROM hubtrade.doc_registry r WHERE r.Doc_Id = p_doc_id;
  CALL hubtrade.Doc__OnStatus(p_doc_id, v_cur, v_from, v_new_date, NULL, 1, p_user_id, p_user_by);

  SELECT t.Doc_Id, t.Action FROM tmp_doc_revert t ORDER BY (t.Doc_Id <> p_doc_id), t.Doc_Id;
  DROP TEMPORARY TABLE IF EXISTS tmp_doc_revert;
END