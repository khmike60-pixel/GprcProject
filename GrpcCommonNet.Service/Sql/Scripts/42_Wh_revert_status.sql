-- 42. Откат последнего перехода статуса складского документа.
--     Новая процедура WhDoc_RevertStatus (кнопка «Откатить статус» в форме
--     документа; право на кнопку проверяет клиент). Откат историю не ведёт:
--     последняя запись истории удаляется. Связанные документы той же операции
--     откатываются или удаляются (созданные ею).
--     Триггеры не меняются (удаление созданного документа — в обход, @ht_installer).
--     Данные не меняются.

DROP PROCEDURE IF EXISTS cwatis.WhDoc_RevertStatus;

DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDoc_RevertStatus`(
  IN p_id            INT,
  IN p_expected_code VARCHAR(30),
  IN p_user_id       INT,
  IN p_user_by       VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Откат последнего перехода статуса складского документа (кнопка
-- «Откатить статус»; право на кнопку проверяет клиент).
--   * Откатывается любой последний переход документа: документ возвращается
--     в статус «из» последней записи истории с датой предыдущей записи.
--     Запись истории удаляется (откат историю не ведёт).
--   * p_expected_code — статус, который видел пользователь; другой — ошибка.
--   * Связанные документы (Basis_Id в обе стороны), изменённые той же операцией
--     (системный переход или создание документа: последняя запись истории
--     записана в ту же операцию — не дальше 2 секунд, одна из записей системная):
--       - переход — откатывается так же (в его предыдущий статус);
--       - создание документа (приём с другого склада при подтверждении
--         отгрузки) — документ удаляется.
--   * Связанный документ, ушедший дальше (у него есть более поздний переход),
--     запрещает откат: сначала нужно откатить его.
--   * Своей транзакции нет: вызывается в транзакции репозитория.
-- Результат: изменённые документы — WhDocument_Id, Action ('U' — изменён,
-- 'D' — удалён); первая строка — сам документ.
-- Используется: WhDocumentRepository.RevertStatusAsync
-- ---------------------------------------------------------------------
  DECLARE v_code     VARCHAR(30);
  DECLARE v_found    INT DEFAULT 0;
  DECLARE v_hid      INT;
  DECLARE v_from     VARCHAR(30);
  DECLARE v_at       DATETIME;
  DECLARE v_sys      TINYINT;
  DECLARE v_done     INT DEFAULT 0;
  DECLARE l_id       INT;
  DECLARE l_number   VARCHAR(50);
  DECLARE l_hid      INT;
  DECLARE l_from     VARCHAR(30);
  DECLARE l_at       DATETIME;
  DECLARE l_sys      TINYINT;
  DECLARE l_same     TINYINT;
  DECLARE cur CURSOR FOR
    SELECT l.WhDocument_Id, l.WhDocument_Number, h.History_Id, h.From_Code, h.create_at, h.Is_System
      FROM cwatis.wh_documents l
      JOIN cwatis.whdocument_status_history h
        ON h.History_Id = (SELECT MAX(x.History_Id) FROM cwatis.whdocument_status_history x
                            WHERE x.WhDocument_Id = l.WhDocument_Id)
     WHERE l.WhDocument_Id <> p_id
       AND (l.Basis_Id = p_id
            OR l.WhDocument_Id = (SELECT d.Basis_Id FROM cwatis.wh_documents d WHERE d.WhDocument_Id = p_id));
  DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = 1;

  DROP TEMPORARY TABLE IF EXISTS tmp_wh_revert;
  CREATE TEMPORARY TABLE tmp_wh_revert (
    WhDocument_Id INT NOT NULL, Action CHAR(1) NOT NULL, History_Id INT NULL, From_Code VARCHAR(30) NULL);

  SELECT 1, d.Status_Code INTO v_found, v_code
    FROM cwatis.wh_documents d
   WHERE d.WhDocument_Id = p_id
     FOR UPDATE;
  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;
  IF IFNULL(p_expected_code, '') <> '' AND p_expected_code <> v_code THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Статус документа уже изменён: обновите документ';
  END IF;

  SELECT h.History_Id, h.From_Code, h.create_at, h.Is_System
    INTO v_hid, v_from, v_at, v_sys
    FROM cwatis.whdocument_status_history h
   WHERE h.WhDocument_Id = p_id
   ORDER BY h.History_Id DESC
   LIMIT 1;
  IF v_hid IS NULL OR v_from IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'У документа нет перехода, который можно откатить';
  END IF;

  INSERT INTO tmp_wh_revert VALUES (p_id, 'U', v_hid, v_from);

  -- Связанные документы: та же операция — откатываются; ушедшие дальше — запрет
  SET v_done = 0;
  OPEN cur;
  read_loop: LOOP
    FETCH cur INTO l_id, l_number, l_hid, l_from, l_at, l_sys;
    IF v_done = 1 THEN LEAVE read_loop; END IF;

    SET l_same = (l_sys = 1 OR v_sys = 1) AND ABS(TIMESTAMPDIFF(SECOND, l_at, v_at)) <= 2;
    IF l_same THEN
      INSERT INTO tmp_wh_revert VALUES (l_id, IF(l_from IS NULL, 'D', 'U'), l_hid, l_from);
    ELSEIF l_hid > v_hid THEN
      CLOSE cur;
      SET @wh_revert_msg = LEFT(CONCAT('Связанный документ № ', IFNULL(l_number, l_id),
                                       ' изменён позже. Сначала откатите статус в нём'), 128);
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @wh_revert_msg;
    END IF;
  END LOOP;
  CLOSE cur;

  -- Удаление документов, созданных этой операцией (триггер удаления — в обход)
  SET @ht_installer = 1;
  DELETE d FROM cwatis.wh_documents d
    JOIN tmp_wh_revert t ON t.WhDocument_Id = d.WhDocument_Id AND t.Action = 'D';
  SET @ht_installer = NULL;

  -- Откат переходов: удалить запись истории, статус — «из», дата — предыдущей записи
  DELETE h FROM cwatis.whdocument_status_history h
    JOIN tmp_wh_revert t ON t.History_Id = h.History_Id AND t.Action = 'U';

  UPDATE cwatis.wh_documents d
    JOIN tmp_wh_revert t ON t.WhDocument_Id = d.WhDocument_Id AND t.Action = 'U'
     SET d.Status_Code   = t.From_Code,
         d.Status_Date   = (SELECT h.Status_Date FROM cwatis.whdocument_status_history h
                             WHERE h.WhDocument_Id = d.WhDocument_Id
                             ORDER BY h.History_Id DESC LIMIT 1),
         d.update_at     = NOW(),
         d.update_by     = p_user_by,
         d.update_userid = NULLIF(p_user_id, 0);

  SELECT t.WhDocument_Id, t.Action FROM tmp_wh_revert t ORDER BY (t.WhDocument_Id <> p_id), t.WhDocument_Id;
  DROP TEMPORARY TABLE IF EXISTS tmp_wh_revert;
END$$
DELIMITER ;
