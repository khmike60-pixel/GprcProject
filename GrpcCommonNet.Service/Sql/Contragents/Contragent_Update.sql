CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Contragent_Update`(
  IN p_id   INT,
  IN p_data JSON)       -- изменяемые поля (см. Contragent_Apply); пустая строка очищает поле
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Изменение контрагента. Меняются только переданные поля, тип не меняется.
--   * Проверки — Contragent_Check.
--   * У неизвестного контрагента (TYPE_SUBJ 2, 3) есть только краткое
--     наименование: записей данных у него нет, другие поля — ошибка.
--   * Данные юрлица и физлица хранятся по датам. Правится текущая запись:
--     последняя с датой не позже сегодняшней. Если передана другая date_beg
--     («Данные действуют с»), создаётся новая запись — копия текущей с
--     изменёнными полями, прежняя остаётся в истории.
--   * Новая дата — позже даты текущей записи и не позже сегодняшнего дня.
--   * Своей транзакции нет: её открывает сервер.
-- Используется: ContragentRepository.UpdateAsync
-- ---------------------------------------------------------------------
  DECLARE v_type INT;
  DECLARE v_row  INT;
  DECLARE v_beg  DATE;
  DECLARE v_date DATE DEFAULT global_db.Contragent_GetValue(p_data, 'date_beg');
  DECLARE v_msg  VARCHAR(300);

  SELECT s.TYPE_SUBJ INTO v_type FROM global_db.m_subject s WHERE s.ID_M_SUBJ = p_id FOR UPDATE;
  IF v_type IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Контрагент не найден';
  END IF;
  IF v_type NOT IN (0, 1) AND JSON_LENGTH(JSON_REMOVE(p_data, '$.name')) > 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'У неизвестного контрагента можно изменить только краткое наименование';
  END IF;

  CALL global_db.Contragent_Check(p_id, v_type, p_data);

  IF v_type IN (0, 1) THEN
    IF v_type = 0 THEN
      SELECT e.ID_M_ENT, e.DATE_BEG INTO v_row, v_beg
        FROM global_db.m_entity e
       WHERE e.ID_M_SUBJ = p_id
       ORDER BY e.DATE_BEG <= CURDATE() DESC, e.DATE_BEG DESC, e.ID_M_ENT DESC
       LIMIT 1;
    ELSE
      SELECT p.ID_M_PERSON, p.DATE_BEG INTO v_row, v_beg
        FROM global_db.m_person p
       WHERE p.ID_M_SUBJ = p_id
       ORDER BY p.DATE_BEG <= CURDATE() DESC, p.DATE_BEG DESC, p.ID_M_PERSON DESC
       LIMIT 1;
    END IF;

    IF v_row IS NULL THEN
      -- Записи данных ещё нет
      IF v_date > CURDATE() THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '«Данные действуют с» не может быть позже сегодняшнего дня';
      END IF;
      IF v_type = 0 THEN
        INSERT INTO global_db.m_entity (ID_M_SUBJ, DATE_BEG) VALUES (p_id, IFNULL(v_date, CURDATE()));
      ELSE
        INSERT INTO global_db.m_person (ID_M_SUBJ, DATE_BEG) VALUES (p_id, IFNULL(v_date, CURDATE()));
      END IF;
      SET v_row = LAST_INSERT_ID();

    ELSEIF v_date IS NOT NULL AND NOT (v_date <=> v_beg) THEN
      IF v_date > CURDATE() THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '«Данные действуют с» не может быть позже сегодняшнего дня';
      END IF;
      IF v_date < v_beg THEN
        SET v_msg = CONCAT('«Данные действуют с» должна быть позже даты текущей записи: ', DATE_FORMAT(v_beg, '%d.%m.%Y'));
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
      END IF;

      -- Копия текущей записи со всеми полями, в том числе теми, которых нет в форме
      IF v_type = 0 THEN
        DROP TEMPORARY TABLE IF EXISTS tmp_contragent_entity;
        CREATE TEMPORARY TABLE tmp_contragent_entity AS SELECT * FROM global_db.m_entity WHERE ID_M_ENT = v_row;
        UPDATE tmp_contragent_entity SET ID_M_ENT = 0, DATE_BEG = v_date;
        INSERT INTO global_db.m_entity SELECT * FROM tmp_contragent_entity;
        SET v_row = LAST_INSERT_ID();
        DROP TEMPORARY TABLE tmp_contragent_entity;
      ELSE
        DROP TEMPORARY TABLE IF EXISTS tmp_contragent_person;
        CREATE TEMPORARY TABLE tmp_contragent_person AS SELECT * FROM global_db.m_person WHERE ID_M_PERSON = v_row;
        UPDATE tmp_contragent_person SET ID_M_PERSON = 0, DATE_BEG = v_date;
        INSERT INTO global_db.m_person SELECT * FROM tmp_contragent_person;
        SET v_row = LAST_INSERT_ID();
        DROP TEMPORARY TABLE tmp_contragent_person;
      END IF;
    END IF;
  END IF;

  CALL global_db.Contragent_Apply(p_id, v_row, p_data);
END