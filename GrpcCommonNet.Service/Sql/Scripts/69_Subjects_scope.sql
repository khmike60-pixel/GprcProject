-- =====================================================================
-- 69. Субъекты локальных прав: массовое изменение склада и организации
-- ---------------------------------------------------------------------
-- Выполнять после 66. Меняется только hubtrade; таблиц, данных и триггеров нет.
--   * SetSubjectsScope — склад и (или) организация сразу у нескольких субъектов.
-- Скрипт можно выполнить повторно.
-- =====================================================================
SET NAMES utf8mb4;
SET @old_mode = @@SESSION.sql_mode;
SET SESSION sql_mode = 'STRICT_TRANS_TABLES';

DROP PROCEDURE IF EXISTS hubtrade.SetSubjectsScope;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`SetSubjectsScope`(
  IN _Ids          JSON,      -- субъекты: [2, 5, 7]
  IN _LocationId   INT,       -- склад, город, регион или страна; 0 — любой; NULL — не менять
  IN _OurCompanyId INT)       -- своя организация; 0 — любая; NULL — не менять
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Массовое изменение склада и (или) своей организации субъектов. Меняются
-- все или ни один. Отказ: у пользователя получились бы два одинаковых
-- субъекта; не осталось бы администратора без ограничений.
-- Возвращает записи всех субъектов.
-- Использует: GetSubjects, CheckLastAdmin
-- Используется: PermissionRepository.SetSubjectsScopeAsync
-- ---------------------------------------------------------------------
  DECLARE v_count INT DEFAULT 0;
  DECLARE v_user  VARCHAR(100);
  DECLARE v_text  VARCHAR(128);

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  START TRANSACTION;

  IF _LocationId > 0 AND NOT EXISTS (
       SELECT 1 FROM global_db.locations l WHERE l.location_id = _LocationId AND l.location_type IN (0, 1, 2)) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Укажите склад, город, регион или страну, а не место хранения';
  END IF;
  IF _OurCompanyId > 0 AND NOT EXISTS (
       SELECT 1 FROM refers.m_oursubject o WHERE o.ID_M_SUBJ = _OurCompanyId) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Это не своя организация';
  END IF;

  SELECT COUNT(*) INTO v_count
    FROM hubtrade.right_subjects s
   WHERE JSON_CONTAINS(_Ids, CAST(s.Subject_Id AS JSON));
  IF v_count <> JSON_LENGTH(_Ids) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Часть субъектов уже удалили. Обновите список.';
  END IF;

  -- Как станет: у пользователя не должно быть двух субъектов с одним складом и организацией
  SELECT MIN(IFNULL(p.MCODE_SUBJ, u.UserName)) INTO v_user
    FROM (SELECT n.user_id
            FROM (SELECT s.Subject_UserId AS user_id, JSON_CONTAINS(_Ids, CAST(s.Subject_Id AS JSON)) AS is_changed,
                         IF(JSON_CONTAINS(_Ids, CAST(s.Subject_Id AS JSON)) AND _LocationId IS NOT NULL,
                            _LocationId, IFNULL(s.Location_Id, 0)) AS location_id,
                         IF(JSON_CONTAINS(_Ids, CAST(s.Subject_Id AS JSON)) AND _OurCompanyId IS NOT NULL,
                            _OurCompanyId, IFNULL(s.OurCompany_Id, 0)) AS company_id
                    FROM hubtrade.right_subjects s) n
           GROUP BY n.user_id, n.location_id, n.company_id
          HAVING COUNT(*) > 1 AND MAX(n.is_changed) = 1) d
    LEFT JOIN refers.m_user u ON u.UserId = d.user_id
    LEFT JOIN global_db.m_subject p ON p.ID_M_SUBJ = u.ID_M_SUBJ;
  IF v_user IS NOT NULL THEN
    SET v_text = CONCAT('Ничего не изменено: у пользователя ', LEFT(v_user, 40), ' стало бы два одинаковых субъекта');
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_text;
  END IF;

  UPDATE hubtrade.right_subjects s
     SET s.Location_Id   = IF(_LocationId IS NULL, s.Location_Id, NULLIF(_LocationId, 0)),
         s.OurCompany_Id = IF(_OurCompanyId IS NULL, s.OurCompany_Id, NULLIF(_OurCompanyId, 0))
   WHERE JSON_CONTAINS(_Ids, CAST(s.Subject_Id AS JSON));

  CALL hubtrade.CheckLastAdmin();

  COMMIT;

  CALL hubtrade.GetSubjects(NULL);
end
$$
DELIMITER ;

SET SESSION sql_mode = @old_mode;

-- ---------------------------------------------------------------------
-- Проверка
-- ---------------------------------------------------------------------
SELECT 'нет процедуры SetSubjectsScope' AS check_name, 1 - COUNT(*) AS must_be_0
  FROM information_schema.ROUTINES
 WHERE ROUTINE_SCHEMA = 'hubtrade' AND ROUTINE_NAME = 'SetSubjectsScope';
