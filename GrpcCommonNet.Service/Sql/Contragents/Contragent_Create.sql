CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Contragent_Create`(
  IN  p_type INT,       -- 0 юрлицо, 1 физлицо
  IN  p_data JSON,      -- поля контрагента (см. Contragent_Apply)
  OUT p_id   INT)
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Создание контрагента: запись m_subject и запись юрлица (m_entity) или
-- физлица (m_person).
--   * Проверки — Contragent_Check.
--   * date_beg («Данные действуют с») не указана — сегодня; позже
--     сегодняшнего дня нельзя.
--   * Юрлицо: полное наименование не указано — берётся краткое.
--   * Физлицо: не указаны краткое наименование — «Фамилия И.О.», полное —
--     «Фамилия Имя Отчество».
--   * Своей транзакции нет: её открывает сервер.
-- Результат: p_id — Id контрагента (m_subject.ID_M_SUBJ).
-- Используется: ContragentRepository.CreateAsync
-- ---------------------------------------------------------------------
  DECLARE v_data  JSON DEFAULT p_data;
  DECLARE v_date  DATE DEFAULT IFNULL(global_db.Contragent_GetValue(p_data, 'date_beg'), CURDATE());
  DECLARE v_sur   TEXT DEFAULT global_db.Contragent_GetValue(p_data, 'surname');
  DECLARE v_first TEXT DEFAULT global_db.Contragent_GetValue(p_data, 'first_name');
  DECLARE v_patr  TEXT DEFAULT global_db.Contragent_GetValue(p_data, 'patronymic');
  DECLARE v_short TEXT;

  IF p_type IS NULL OR p_type NOT IN (0, 1) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неизвестный тип контрагента';
  END IF;
  IF v_date > CURDATE() THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '«Данные действуют с» не может быть позже сегодняшнего дня';
  END IF;

  IF p_type = 1 AND v_sur IS NOT NULL AND v_first IS NOT NULL THEN
    SET v_short = CONCAT(v_sur, ' ', LEFT(v_first, 1), '.', IFNULL(CONCAT(LEFT(v_patr, 1), '.'), ''));
    IF global_db.Contragent_GetValue(v_data, 'name') IS NULL THEN
      SET v_data = JSON_SET(v_data, '$.name', LEFT(v_short, 30));
    END IF;
    IF global_db.Contragent_GetValue(v_data, 'short') IS NULL THEN
      SET v_data = JSON_SET(v_data, '$.short', LEFT(v_short, 50));
    END IF;
    IF global_db.Contragent_GetValue(v_data, 'full_name') IS NULL THEN
      SET v_data = JSON_SET(v_data, '$.full_name', LEFT(CONCAT_WS(' ', v_sur, v_first, v_patr), 100));
    END IF;
  ELSEIF p_type = 0 AND global_db.Contragent_GetValue(v_data, 'full_name') IS NULL THEN
    SET v_data = JSON_SET(v_data, '$.full_name', IFNULL(global_db.Contragent_GetValue(v_data, 'name'), ''));
  END IF;

  CALL global_db.Contragent_Check(NULL, p_type, v_data);

  INSERT INTO global_db.m_subject (TYPE_SUBJ, DisplayRegNumb) VALUES (p_type, p_type);
  SET p_id = LAST_INSERT_ID();

  IF p_type = 0 THEN
    INSERT INTO global_db.m_entity (ID_M_SUBJ, DATE_BEG) VALUES (p_id, v_date);
  ELSE
    INSERT INTO global_db.m_person (ID_M_SUBJ, DATE_BEG) VALUES (p_id, v_date);
  END IF;
  CALL global_db.Contragent_Apply(p_id, LAST_INSERT_ID(), v_data);
END
