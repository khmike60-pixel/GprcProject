-- 43. Склады и места хранения.
--     * global_db.locations: тип 2 — склад (только в городе или районе),
--       новый тип 3 — место хранения (в складе или в другом месте:
--       комната → стеллаж → полка).
--     * Вложенные записи типа 2 (склады внутри складов: 3, 5, 6, 8, 12, 13,
--       81, 87) становятся местами хранения (тип 3). Id не меняются —
--       ссылки bookkeep.depcards и refers.location остаются.
--     * Краткое обозначение (КО): location_code (1–2 символа, латиница
--       и цифры) и полное location_codes (A-C-1). КО заполняются по порядку:
--       склады A, B, C… (по пути и названию), места 1, 2, 3… у каждого
--       родителя (по названию).
--     * Уникальность: наименование — среди складов и мест одного родителя;
--       КО склада — среди всех складов; КО места — у одного родителя.
--     * Процедуры: Location__CheckParent, Location__RebuildPaths,
--       Location_Insert (+ p_code), Location_Update (+ p_new_code),
--       новые Location__CheckNameCode, Location__WarehouseId.
--     * Совместимость для бухгалтерии: представление global_db.places и
--       процедуры Create_Places, Update_Places, upd_places_tree,
--       Places_NodeMove, Delete_Places, refers.del_places — склады и места
--       (тип 2 и 3).
--     ВНИМАНИЕ: Location_Insert и Location_Update получили новый параметр —
--     сервер нужно обновить вместе со скриптом.
--     Триггеры не меняются.

-- 1. Колонки КО и уникальность наименований и КО складов и мест
ALTER TABLE global_db.locations
  MODIFY COLUMN location_type INT NOT NULL DEFAULT '0'
    COMMENT 'Тип: 0 — страна; 1 — регион, город, район; 2 — склад; 3 — место хранения (комната, стеллаж, полка)',
  ADD COLUMN location_code VARCHAR(2) NULL
    COMMENT 'Краткое обозначение склада или места хранения (1–2 символа)' AFTER location_name,
  ADD COLUMN location_codes VARCHAR(100) NULL
    COMMENT 'Полное краткое обозначение от склада через ''-'' (A-C-1); у стран и городов NULL' AFTER location_names,
  ADD UNIQUE KEY ux_locations_name ((IF(location_type >= 2, location_ParentId, NULL)), (IF(location_type >= 2, location_name, NULL))),
  ADD UNIQUE KEY ux_locations_wh_code ((IF(location_type = 2, location_code, NULL))),
  ADD UNIQUE KEY ux_locations_place_code ((IF(location_type = 3, location_ParentId, NULL)), (IF(location_type = 3, location_code, NULL))),
  COMMENT = 'Места расположения: страна, регион/город (район), склад, место хранения (комната, стеллаж, полка).';

-- 2. Склады внутри складов — места хранения
UPDATE global_db.locations l
  JOIN (SELECT c.location_id
          FROM global_db.locations c
          JOIN global_db.locations a
            ON a.location_type = 2
           AND a.location_id <> c.location_id
           AND FIND_IN_SET(a.location_id, c.location_ids) > 0
         WHERE c.location_type = 2
         GROUP BY c.location_id) x ON x.location_id = l.location_id
   SET l.location_type = 3;

-- 3. КО складов: A, B, … Z, AA, AB, …
UPDATE global_db.locations l
  JOIN (SELECT w.location_id, ROW_NUMBER() OVER (ORDER BY w.location_names, w.location_id) AS n
          FROM global_db.locations w
         WHERE w.location_type = 2) x ON x.location_id = l.location_id
   SET l.location_code = IF(x.n <= 26,
                            CHAR(64 + x.n USING ascii),
                            CONCAT(CHAR(64 + FLOOR((x.n - 1) / 26) USING ascii), CHAR(65 + MOD(x.n - 1, 26) USING ascii)))
 WHERE l.location_code IS NULL;

-- 4. КО мест хранения: 1, 2, 3 … у каждого родителя
UPDATE global_db.locations l
  JOIN (SELECT m.location_id, ROW_NUMBER() OVER (PARTITION BY m.location_ParentId ORDER BY m.location_name, m.location_id) AS n
          FROM global_db.locations m
         WHERE m.location_type = 3) x ON x.location_id = l.location_id
   SET l.location_code = CAST(x.n AS CHAR)
 WHERE l.location_code IS NULL;

-- 5. Полные КО (A-C-1)
UPDATE global_db.locations l
  JOIN (WITH RECURSIVE t AS (
          SELECT w.location_id AS id, CAST(w.location_code AS CHAR(100)) AS codes
            FROM global_db.locations w
           WHERE w.location_type = 2
          UNION ALL
          SELECT c.location_id, NULLIF(CONCAT_WS('-', t.codes, NULLIF(c.location_code, '')), '')
            FROM global_db.locations c
            JOIN t ON c.location_ParentId = t.id
           WHERE c.location_type = 3)
        SELECT id, codes FROM t) x ON x.id = l.location_id
   SET l.location_codes = x.codes;

-- 6. Процедуры

DROP FUNCTION IF EXISTS global_db.Location__WarehouseId;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` FUNCTION `global_db`.`Location__WarehouseId`(
  p_ids VARCHAR(1000))            -- путь location_ids места (через запятую)
  RETURNS INT
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: склад (тип 2) на пути location_ids; NULL — пути склада нет
-- (страна, город). Для склада — он сам, для места хранения — его склад.
-- Используется: Location__CheckParent, Location__CheckNameCode
-- ---------------------------------------------------------------------
  DECLARE v_id INT DEFAULT NULL;

  SELECT l.location_id INTO v_id
    FROM global_db.locations l
   WHERE l.location_type = 2
     AND FIND_IN_SET(l.location_id, p_ids) > 0
   LIMIT 1;

  RETURN v_id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS global_db.Location__CheckParent;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Location__CheckParent`(
  IN p_id        INT,
  IN p_type      INT,
  IN p_parent_id INT)
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: проверяет, что место типа p_type может входить в p_parent_id.
--   0 — страна: только корень;
--   1 — регион, город, район: в страну или в другой город;
--   2 — склад: только в город или район;
--   3 — место хранения (комната, стеллаж, полка): в склад или в другое место.
-- p_id — перемещаемое место (NULL при создании): новый родитель не может
-- быть им самим или его потомком; место хранения нельзя перенести
-- в другой склад (это перемещение товара — только документом).
-- Используется: Location_Insert, Location_Update и процедуры совместимости
-- ---------------------------------------------------------------------
  DECLARE v_parent_type INT DEFAULT NULL;
  DECLARE v_parent_ids  VARCHAR(1000) DEFAULT NULL;
  DECLARE v_ids         VARCHAR(1000) DEFAULT NULL;

  IF p_type IS NULL OR p_type NOT IN (0, 1, 2, 3) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неизвестный тип места расположения';
  END IF;

  IF p_parent_id IS NULL THEN
    IF p_type <> 0 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Город, склад или место хранения должны входить в другое место расположения';
    END IF;
  ELSE
    IF p_type = 0 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Страна не может входить в другое место расположения';
    END IF;

    SELECT l.location_type, l.location_ids INTO v_parent_type, v_parent_ids
      FROM global_db.locations l
     WHERE l.location_id = p_parent_id;

    IF v_parent_type IS NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Родительское место расположения не найдено';
    END IF;
    IF p_type = 1 AND v_parent_type NOT IN (0, 1) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Город или район может входить только в страну или в другой город';
    END IF;
    IF p_type = 2 AND v_parent_type <> 1 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Склад может входить только в город или район';
    END IF;
    IF p_type = 3 AND v_parent_type NOT IN (2, 3) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Место хранения может входить только в склад или в другое место хранения';
    END IF;

    IF p_id IS NOT NULL THEN
      IF p_parent_id = p_id OR FIND_IN_SET(p_id, v_parent_ids) > 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Место расположения нельзя перенести в само себя или в своего потомка';
      END IF;

      -- Место хранения остаётся в своём складе
      IF p_type = 3 THEN
        SELECT l.location_ids INTO v_ids FROM global_db.locations l WHERE l.location_id = p_id;
        IF global_db.Location__WarehouseId(v_ids) <> global_db.Location__WarehouseId(v_parent_ids) THEN
          SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Место хранения нельзя перенести в другой склад';
        END IF;
      END IF;
    END IF;
  END IF;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS global_db.Location__CheckNameCode;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Location__CheckNameCode`(
  IN    p_id        INT,            -- изменяемое место; NULL — создаётся новое
  IN    p_type      INT,            -- тип места
  IN    p_parent_id INT,            -- родитель (новый или текущий)
  IN    p_name      VARCHAR(250),   -- наименование (уже без пробелов по краям)
  INOUT p_code      VARCHAR(10))    -- краткое обозначение; возвращается приведённым
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: проверка наименования и краткого обозначения (КО) склада
-- и места хранения.
--   * КО: 1–2 символа, латинские буквы и цифры; приводится к верхнему
--     регистру. Обязательно для складов (2) и мест хранения (3);
--     у стран и городов КО нет (NULL).
--   * Наименование — уникально среди складов и мест одного родителя.
--   * КО склада — уникально среди всех складов;
--     КО места хранения — уникально у одного родителя.
-- Используется: Location_Insert, Location_Update
-- ---------------------------------------------------------------------
  DECLARE v_msg VARCHAR(500);

  IF p_type < 2 THEN
    SET p_code = NULL;
  ELSE
    SET p_code = UPPER(TRIM(IFNULL(p_code, '')));

    IF p_code = '' THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указано краткое обозначение склада или места хранения';
    END IF;
    IF NOT REGEXP_LIKE(p_code, '^[A-Z0-9]{1,2}$', 'c') THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Краткое обозначение — 1 или 2 символа: латинские буквы и цифры';
    END IF;

    IF EXISTS (SELECT 1 FROM global_db.locations l
                WHERE l.location_ParentId = p_parent_id
                  AND l.location_type >= 2
                  AND l.location_name = p_name
                  AND l.location_id <> IFNULL(p_id, 0)) THEN
      SET v_msg = CONCAT('Наименование «', p_name, '» уже есть у этого родителя');
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;

    IF p_type = 2 THEN
      SELECT CONCAT('Краткое обозначение «', p_code, '» уже есть у склада «', l.location_name, '»') INTO v_msg
        FROM global_db.locations l
       WHERE l.location_type = 2
         AND l.location_code = p_code
         AND l.location_id <> IFNULL(p_id, 0)
       LIMIT 1;
    ELSE
      SELECT CONCAT('Краткое обозначение «', p_code, '» уже есть у места «', l.location_name, '»') INTO v_msg
        FROM global_db.locations l
       WHERE l.location_ParentId = p_parent_id
         AND l.location_type = 3
         AND l.location_code = p_code
         AND l.location_id <> IFNULL(p_id, 0)
       LIMIT 1;
    END IF;
    IF v_msg IS NOT NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;
  END IF;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS global_db.Location__RebuildPaths;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Location__RebuildPaths`(
  IN p_id INT)
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: пересчитывает пути у места p_id и у всех его потомков
-- по ссылкам на родителей:
--   location_ids   — Id от корня через запятую;
--   location_names — названия от корня через ' / ';
--   location_codes — полное краткое обозначение склада и мест хранения
--                    через '-' (A-C-1); пустые КО пропускаются;
--                    у стран и городов — NULL.
-- Используется: Location_Insert, Location_Update и процедуры совместимости
-- (Create_GeoLocation, Update_Places и др.)
-- ---------------------------------------------------------------------
  DECLARE v_ids   VARCHAR(1000) DEFAULT NULL;
  DECLARE v_names VARCHAR(2000) DEFAULT NULL;
  DECLARE v_codes VARCHAR(100)  DEFAULT NULL;

  SELECT p.location_ids, p.location_names, IF(p.location_type >= 2, p.location_codes, NULL)
    INTO v_ids, v_names, v_codes
    FROM global_db.locations t
    JOIN global_db.locations p ON p.location_id = t.location_ParentId
   WHERE t.location_id = p_id;

  WITH RECURSIVE tree AS (
    SELECT t.location_id AS id,
           CAST(IF(v_ids IS NULL, t.location_id, CONCAT(v_ids, ',', t.location_id)) AS CHAR(1000)) AS ids,
           CAST(IF(v_names IS NULL, t.location_name, CONCAT(v_names, ' / ', t.location_name)) AS CHAR(2000)) AS names,
           CAST(IF(t.location_type >= 2, NULLIF(CONCAT_WS('-', v_codes, NULLIF(t.location_code, '')), ''), NULL) AS CHAR(100)) AS codes
      FROM global_db.locations t
     WHERE t.location_id = p_id
    UNION ALL
    SELECT c.location_id,
           CONCAT(tr.ids, ',', c.location_id),
           CONCAT(tr.names, ' / ', c.location_name),
           IF(c.location_type >= 2, NULLIF(CONCAT_WS('-', tr.codes, NULLIF(c.location_code, '')), ''), NULL)
      FROM global_db.locations c
      JOIN tree tr ON c.location_ParentId = tr.id
  )
  UPDATE global_db.locations l
    JOIN tree x ON x.id = l.location_id
     SET l.location_ids = x.ids,
         l.location_names = x.names,
         l.location_codes = x.codes;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS global_db.Location_Insert;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Location_Insert`(
  IN p_parent_id INT,           -- родитель; NULL или 0 — корень (только для страны)
  IN p_name      VARCHAR(250),  -- наименование
  IN p_type      INT,           -- 0 страна, 1 регион/город/район, 2 склад, 3 место хранения
  IN p_data      TEXT,          -- дополнительные данные JSON (коды, телефон); NULL — {}
  IN p_code      VARCHAR(10))   -- краткое обозначение склада или места хранения (1–2 символа)
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Создание места расположения в global_db.locations.
--   * Тип проверяется по родителю (Location__CheckParent).
--   * Наименование и краткое обозначение склада и места хранения
--     проверяются на формат и уникальность (Location__CheckNameCode).
--   * Пути location_ids / location_names / location_codes строятся по родителю.
-- Результат: созданная строка locations.
-- Используется: LocationRepository.CreateAsync
-- ---------------------------------------------------------------------
  DECLARE v_parent INT DEFAULT NULLIF(p_parent_id, 0);
  DECLARE v_name   VARCHAR(250) DEFAULT TRIM(IFNULL(p_name, ''));
  DECLARE v_code   VARCHAR(10) DEFAULT p_code;
  DECLARE v_id     INT;

  IF v_name = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указано наименование места расположения';
  END IF;

  CALL global_db.Location__CheckParent(NULL, p_type, v_parent);
  CALL global_db.Location__CheckNameCode(NULL, p_type, v_parent, v_name, v_code);

  INSERT INTO global_db.locations (location_ParentId, location_name, location_code, location_type, location_data)
  VALUES (v_parent, v_name, v_code, p_type, IF(TRIM(IFNULL(p_data, '')) = '', JSON_OBJECT(), CAST(p_data AS JSON)));

  SET v_id = LAST_INSERT_ID();
  CALL global_db.Location__RebuildPaths(v_id);

  SELECT * FROM global_db.locations WHERE location_id = v_id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS global_db.Location_Update;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Location_Update`(
  IN p_id              INT,           -- изменяемое место
  IN p_target_parentId INT,           -- новый родитель; NULL или 0 — не менять
  IN p_new_name        VARCHAR(250),  -- новое наименование; пусто — не менять
  IN p_data            TEXT,          -- новые данные JSON; пусто — не менять
  IN p_new_code        VARCHAR(10))   -- новое краткое обозначение; пусто — не менять
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Изменение места расположения в global_db.locations.
--   * Тип места не меняется. Новый родитель проверяется по типу и на
--     зацикливание; место хранения остаётся в своём складе
--     (Location__CheckParent).
--   * Наименование и краткое обозначение склада и места хранения
--     проверяются с учётом нового родителя (Location__CheckNameCode).
--   * Пути пересчитываются у места и всех его потомков.
-- Результат: изменённая строка locations.
-- Используется: LocationRepository.UpdateAsync
-- ---------------------------------------------------------------------
  DECLARE v_type   INT DEFAULT NULL;
  DECLARE v_parent INT DEFAULT NULLIF(p_target_parentId, 0);
  DECLARE v_name   VARCHAR(250);
  DECLARE v_code   VARCHAR(10);

  SELECT l.location_type,
         IFNULL(v_parent, l.location_ParentId),
         IF(TRIM(IFNULL(p_new_name, '')) = '', l.location_name, TRIM(p_new_name)),
         IF(TRIM(IFNULL(p_new_code, '')) = '', l.location_code, p_new_code)
    INTO v_type, v_parent, v_name, v_code
    FROM global_db.locations l
   WHERE l.location_id = p_id;

  IF v_type IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Место расположения не найдено';
  END IF;

  IF NULLIF(p_target_parentId, 0) IS NOT NULL THEN
    CALL global_db.Location__CheckParent(p_id, v_type, v_parent);
  END IF;
  CALL global_db.Location__CheckNameCode(p_id, v_type, v_parent, v_name, v_code);

  UPDATE global_db.locations l
     SET l.location_ParentId = v_parent,
         l.location_name = v_name,
         l.location_code = v_code,
         l.location_data = IF(TRIM(IFNULL(p_data, '')) = '', l.location_data, CAST(p_data AS JSON))
   WHERE l.location_id = p_id;

  CALL global_db.Location__RebuildPaths(p_id);

  SELECT * FROM global_db.locations WHERE location_id = p_id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS global_db.Create_Places;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Create_Places`(IN _Place_ParentId int, IN _Place_Name varchar(255), IN _Place_Names varchar(5000), IN _Place_Ids varchar(1000), IN _Place_GeoLocationId int)
BEGIN
-- Совместимость: places заменена на locations. Родитель — место
-- _Place_ParentId, а если его нет — город _Place_GeoLocationId.
-- В городе создаётся склад (тип 2), в складе или месте — место хранения (тип 3).
-- Краткое обозначение не задаётся (его заполняют в форме «Склады и места»).
  DECLARE v_parent INT DEFAULT COALESCE(NULLIF(_Place_ParentId, 0), NULLIF(_Place_GeoLocationId, 0));
  DECLARE v_id     INT;
  DECLARE v_type   INT DEFAULT 2;

  SET _Place_Name = REPLACE(_Place_Name, '%', '*');
  SELECT IF(p.location_type IN (2, 3), 3, 2) INTO v_type
    FROM global_db.locations p
   WHERE p.location_id = v_parent;

  CALL global_db.Location__CheckParent(NULL, v_type, v_parent);

  INSERT INTO global_db.locations (location_ParentId, location_name, location_type, location_data)
  VALUES (v_parent, _Place_Name, v_type, JSON_OBJECT());
  SET v_id = LAST_INSERT_ID();
  CALL global_db.Location__RebuildPaths(v_id);

  SELECT v_id AS _Place_Id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS global_db.Places_NodeMove;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Places_NodeMove`(IN _Place_Id int, IN _Place_ParentId int, IN _Place_Ids varchar(1000), IN _Place_Names varchar(5000), IN _Place_GeoLocationId int, IN _MoveNode_Name varchar(255))
BEGIN
-- Совместимость: places заменена на locations (склады и места хранения, тип 2 и 3). Новый родитель —
-- место _Place_ParentId, а если его нет — город _Place_GeoLocationId.
  DECLARE v_parent INT DEFAULT COALESCE(NULLIF(_Place_ParentId, 0), NULLIF(_Place_GeoLocationId, 0));
  DECLARE v_type   INT DEFAULT NULL;

  SELECT l.location_type INTO v_type
    FROM global_db.locations l
   WHERE l.location_id = _Place_Id
     AND l.location_type IN (2, 3);

  IF v_type IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Склад или место хранения не найдены';
  END IF;

  CALL global_db.Location__CheckParent(_Place_Id, v_type, v_parent);

  UPDATE global_db.locations l
     SET l.location_ParentId = v_parent
   WHERE l.location_id = _Place_Id
     AND l.location_type IN (2, 3);

  CALL global_db.Location__RebuildPaths(_Place_Id);

  SELECT _Place_Id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS global_db.Update_Places;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Update_Places`(IN _Place_Id int, IN _Place_Name varchar(255), IN _Place_Names varchar(5000), IN _Place_Ids varchar(1000))
BEGIN
-- Совместимость: places заменена на locations (склады и места хранения, тип 2 и 3). Переименование места.
  SET _Place_Name = REPLACE(REPLACE(_Place_Name, '%', '*'), ' / ', '/');

  UPDATE global_db.locations l
     SET l.location_name = _Place_Name
   WHERE l.location_id = _Place_Id
     AND l.location_type IN (2, 3);

  CALL global_db.Location__RebuildPaths(_Place_Id);

  SELECT _Place_Id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS global_db.upd_places_tree;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`upd_places_tree`(IN p_name varchar(255), IN p_id int)
BEGIN
-- Совместимость: places заменена на locations (склады и места хранения, тип 2 и 3). Переименование места.
  UPDATE global_db.locations l
     SET l.location_name = p_name
   WHERE l.location_id = p_id
     AND l.location_type IN (2, 3);

  CALL global_db.Location__RebuildPaths(p_id);
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS global_db.Delete_Places;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Delete_Places`(IN _Place_Id int)
BEGIN
-- Совместимость: places заменена на locations (склады и места хранения, тип 2 и 3). Ссылки на удаляемое
-- место переводятся на родительское место (если родитель — город, ссылка
-- снимается), затем место удаляется. Одна транзакция.
  DECLARE result   INT DEFAULT 0;
  DECLARE v_parent INT DEFAULT NULL;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  SELECT IF(p.location_type IN (2, 3), p.location_id, NULL) INTO v_parent
    FROM global_db.locations l
    LEFT JOIN global_db.locations p ON p.location_id = l.location_ParentId
   WHERE l.location_id = _Place_Id
     AND l.location_type IN (2, 3);

  START TRANSACTION;
  CALL global_db.UpdatePlacesForeignKeys(v_parent, _Place_Id);

  DELETE FROM global_db.locations
   WHERE location_id = _Place_Id
     AND location_type IN (2, 3);
  SET result = IF(ROW_COUNT() > 0, 1, 0);

  IF result = 0 THEN
    ROLLBACK;
  ELSE
    COMMIT;
  END IF;

  SELECT result AS IsDeleted;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS refers.del_places;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `refers`.`del_places`(IN _Ids text)
BEGIN
-- Совместимость: global_db.places заменена на global_db.locations (склады и места хранения, тип 2 и 3).
-- Удаляет места из списка вместе со всеми вложенными местами.
  DECLARE v_ids TEXT DEFAULT REPLACE(IFNULL(_Ids, ''), ' ', '');

  IF v_ids <> '' AND v_ids NOT REGEXP '^[0-9]+(,[0-9]+)*$' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неверный список Id мест';
  END IF;

  IF v_ids <> '' THEN
    DELETE FROM global_db.locations
     WHERE location_type IN (2, 3)
       AND EXISTS (SELECT 1
                     FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
                    WHERE FIND_IN_SET(j.id, location_ids) > 0)
     ORDER BY CHAR_LENGTH(location_ids) - CHAR_LENGTH(REPLACE(location_ids, ',', '')) DESC;
  END IF;
END$$
DELIMITER ;

-- 7. Представление совместимости places: склады и места хранения
-- Совместимость: places заменена на locations. Склады и места хранения (тип 2 и 3);
-- Place_ParentId — родительский склад или место (у склада — NULL),
-- Place_GeoLocationId — ближайший город или страна.
CREATE OR REPLACE ALGORITHM=UNDEFINED DEFINER=`bookkeep`@`%` SQL SECURITY DEFINER VIEW `global_db`.`places` AS
SELECT l.location_id AS Place_Id,
       IF(p.location_type IN (2, 3), l.location_ParentId, NULL) AS Place_ParentId,
       l.location_name AS Place_Name,
       IF(g.location_id IS NULL, l.location_ids, SUBSTR(l.location_ids, CHAR_LENGTH(g.location_ids) + 2)) AS Place_Ids,
       IF(g.location_id IS NULL, l.location_names, SUBSTR(l.location_names, CHAR_LENGTH(g.location_names) + 4)) AS Place_Names,
       g.location_id AS Place_GeoLocationId,
       0 AS Place_Lock
  FROM global_db.locations l
  LEFT JOIN global_db.locations p ON p.location_id = l.location_ParentId
  LEFT JOIN global_db.locations g
         ON g.location_id = (SELECT a.location_id
                               FROM global_db.locations a
                              WHERE a.location_type < 2
                                AND FIND_IN_SET(a.location_id, l.location_ids) > 0
                              ORDER BY CHAR_LENGTH(a.location_ids) DESC
                              LIMIT 1)
 WHERE l.location_type IN (2, 3);
