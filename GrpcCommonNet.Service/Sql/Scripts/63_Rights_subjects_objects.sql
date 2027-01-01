-- =====================================================================
-- 63. Локальные права: субъект (пользователь + склад + своя организация),
--     новые объекты прав и роли
-- ---------------------------------------------------------------------
-- Меняется только hubtrade. global_db не меняется, триггеров нет.
--   1. right_subjects: Location_Id (склад, город, регион или страна) и
--      OurCompany_Id (своя организация). NULL — «любой». Уникальна тройка
--      пользователь + склад + организация. Нынешние субъекты остаются как
--      «любой склад, любая организация».
--   2. right_objects: Right_Object_IsAction (1 — действие: разрешено 30 или
--      нет 0). Наименование уникально в пределах родителя, а не во всём
--      дереве: «Подтвердить» есть у каждого вида документа.
--   3. УДАЛЯЮТСЯ старые объекты прав (30) и роли (6) старой программы вместе
--      с их назначениями. Группа «Локальные права» остаётся.
--   4. Новые объекты: документы по видам с действиями, остатки, настройка.
--   5. Роли: «Менеджер по продаже» и новая «Кладовщик» получают начальные
--      права. Права, настроенные позже вручную, повторный запуск не меняет.
--   6. GetSubjectId: у пользователя может быть несколько субъектов.
-- Скрипт можно выполнить повторно.
-- =====================================================================
SET NAMES utf8mb4;
SET @old_mode = @@SESSION.sql_mode;
SET SESSION sql_mode = 'STRICT_TRANS_TABLES';

-- ---------------------------------------------------------------------
-- 1. Таблицы
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS hubtrade.__s63_tables;
DELIMITER $$
CREATE PROCEDURE hubtrade.__s63_tables()
BEGIN
  IF NOT EXISTS (SELECT 1 FROM information_schema.COLUMNS
                  WHERE TABLE_SCHEMA = 'hubtrade' AND TABLE_NAME = 'right_subjects'
                    AND COLUMN_NAME = 'Location_Id') THEN
    ALTER TABLE hubtrade.right_subjects
      ADD COLUMN Location_Id INT NULL
        COMMENT 'Склад, город, регион или страна (global_db.locations): действует на все склады внутри; NULL — любой склад' AFTER Subject_UserId,
      ADD COLUMN OurCompany_Id INT NULL
        COMMENT 'Своя организация (global_db.m_subject); NULL — любая' AFTER Location_Id,
      MODIFY COLUMN Subject_IsAdmin TINYINT(1) NOT NULL DEFAULT 0
        COMMENT '1 — права не проверяются (в пределах склада и организации этой строки)',
      ADD KEY ix_right_subjects_user (Subject_UserId),
      ADD UNIQUE KEY uq_right_subjects (Subject_UserId, (IFNULL(Location_Id, 0)), (IFNULL(OurCompany_Id, 0))),
      DROP KEY UK_subjects_Subject_UserId,
      ADD CONSTRAINT fk_right_subjects_location FOREIGN KEY (Location_Id)
        REFERENCES global_db.locations (location_id),
      ADD CONSTRAINT fk_right_subjects_company FOREIGN KEY (OurCompany_Id)
        REFERENCES global_db.m_subject (ID_M_SUBJ),
      COMMENT = 'Субъекты локальных прав: пользователь + склад + своя организация';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM information_schema.COLUMNS
                  WHERE TABLE_SCHEMA = 'hubtrade' AND TABLE_NAME = 'right_objects'
                    AND COLUMN_NAME = 'Right_Object_IsAction') THEN
    ALTER TABLE hubtrade.right_objects
      ADD COLUMN Right_Object_IsAction TINYINT(1) NOT NULL DEFAULT 0
        COMMENT '1 — действие: разрешено (30) или нет (0); 0 — раздел с уровнем доступа' AFTER Right_Object_IsGroup,
      ADD UNIQUE KEY uq_right_objects_parent_name (Right_Object_ParentId, Right_Object_Name),
      DROP KEY IDX_right_objects_Right_Object_Name;
  END IF;
END$$
DELIMITER ;
CALL hubtrade.__s63_tables();
DROP PROCEDURE hubtrade.__s63_tables;

-- ---------------------------------------------------------------------
-- 2. Функция
-- ---------------------------------------------------------------------
DROP FUNCTION IF EXISTS hubtrade.GetSubjectId;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`GetSubjectId`(
  _UserId INT)      -- пользователь (refers.m_user)
    RETURNS INT
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Субъект локальных прав пользователя. Строк у пользователя может быть
-- несколько (разные склады и организации): возвращается самая общая —
-- «любой склад, любая организация», иначе первая. Нет ни одной — 0.
-- Используется: PermissionRepository.GetSubjectsAsync
-- ---------------------------------------------------------------------
  DECLARE v_subject_id INT DEFAULT 0;

  SELECT IFNULL((
    SELECT s.Subject_Id
      FROM hubtrade.right_subjects s
     WHERE s.Subject_UserId = _UserId
     ORDER BY (s.Location_Id IS NULL) + (s.OurCompany_Id IS NULL) DESC, s.Subject_Id
     LIMIT 1), 0) INTO v_subject_id;

  RETURN v_subject_id;
end$$
DELIMITER ;

-- ---------------------------------------------------------------------
-- 3. Данные
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS hubtrade.__s63_data;
DELIMITER $$
CREATE PROCEDURE hubtrade.__s63_data()
BEGIN
  DECLARE v_added INT DEFAULT 1;
  DECLARE v_manager INT;
  DECLARE v_keeper INT;
  DECLARE v_standard INT;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  START TRANSACTION;

  -- Старые объекты прав и роли: только при первом запуске (права ролей и
  -- назначения удаляются каскадом)
  IF NOT EXISTS (SELECT 1 FROM hubtrade.right_objects WHERE Right_Object_Code LIKE 'Doc.%') THEN
    DELETE FROM hubtrade.right_objects
     WHERE Right_Object_Code IN (
       'PCPL_Group', 'PC_Group', 'PC_Lines', 'PL_Group', 'PL_Grid', 'QntEdit', 'PriceEdit',
       'PL_Lines', 'PL_Quantity', 'PL_Operations', 'PL_ShowGroup', 'PL_ShowEdit', 'PL_ShowFull',
       'PL_ShowLook', 'PL_DefaultParams', 'PL_Print',
       'Contracts', 'ContractsForm', 'ContractSubType', 'ContractType',
       'ContractSubType_Parameters', 'ContractType_JSONEdit',
       'Report_Group', 'OrgGroups', 'Reports',
       'TgMembersGroup', 'TgMembersForm', 'TgMembersEdit',
       'Site_Group', 'New code 3');

    DELETE FROM hubtrade.roles
     WHERE Role_Name IN (
       'Работа с данными на сайте', 'Работа с прайс-листом', 'Полные права для разработчика',
       'Работа с Telegram пользователями', 'Утверждение Telegram пользователей',
       'Настройка шаблонов печати');
  END IF;

  -- Документы по видам: код «Doc.» + код типа. Родитель добавляется раньше
  WHILE v_added > 0 DO
    INSERT INTO hubtrade.right_objects
      (Right_Object_ParentId, Right_Object_IsGroup, Right_Object_IsAction, Right_Object_Code, Right_Object_Name)
    SELECT IFNULL(po.Right_Object_Id, 0),
           EXISTS (SELECT 1 FROM hubtrade.documenttypes c
                    WHERE c.ParentId = t.DocumentType_Id AND c.Doc_Kind = 'WH')
             OR t.DocumentType_Code = 'Contracts',
           0, CONCAT('Doc.', t.DocumentType_Code), t.DocumentType_Name
      FROM hubtrade.documenttypes t
      LEFT JOIN hubtrade.documenttypes p ON p.DocumentType_Id = t.ParentId
      LEFT JOIN hubtrade.right_objects po ON po.Right_Object_Code = CONCAT('Doc.', p.DocumentType_Code)
      LEFT JOIN hubtrade.right_objects o ON o.Right_Object_Code = CONCAT('Doc.', t.DocumentType_Code)
     WHERE o.Right_Object_Id IS NULL
       AND (IFNULL(t.ParentId, 0) = 0 OR po.Right_Object_Id IS NOT NULL)
       AND t.DocumentType_Code IN (
         'WhDocuments', 'WhOutgoing', 'Requests_OutGroup', 'Request_Shipment', 'Request_Reserve',
         'Orders_OutGroup', 'Order_Output', 'Order_WriteOff', 'Order_Reserve', 'Order_TransferOut',
         'WhIncoming', 'Requests_InpGroup', 'Request_Input',
         'Orders_InpGroup', 'Order_Input', 'Order_Surplus', 'Order_TransferIn',
         'WhInventory', 'Inventory_Act', 'Order_Move',
         'Contracts', 'ContractSale', 'ContractPurchase');
    SET v_added = ROW_COUNT();
  END WHILE;

  -- Действия: смена статуса (по разрешённым переходам вида) и откат
  INSERT INTO hubtrade.right_objects
    (Right_Object_ParentId, Right_Object_IsGroup, Right_Object_IsAction, Right_Object_Code, Right_Object_Name)
  SELECT a.Parent_Id, 0, 1, a.Code, a.Name
    FROM (
      SELECT DISTINCT o.Right_Object_Id AS Parent_Id,
             CONCAT(o.Right_Object_Code, '.', s.DocumentStatus_Code) AS Code,
             CASE s.DocumentStatus_Code
               WHEN 'DRAFT'     THEN 'Вернуть в черновик'
               WHEN 'CONFIRMED' THEN 'Подтвердить'
               WHEN 'INPROCESS' THEN 'Начать исполнение'
               WHEN 'EXECUTED'  THEN 'Исполнить'
               WHEN 'REJECTED'  THEN 'Отклонить'
               WHEN 'CANCELLED' THEN 'Отменить'
             END AS Name
        FROM hubtrade.right_objects o
        JOIN hubtrade.documenttypes t ON CONCAT('Doc.', t.DocumentType_Code) = o.Right_Object_Code
        JOIN hubtrade.documentstatus_transitions tr ON tr.View_Type_Id = t.DocumentType_Id AND tr.Is_System = 0
        JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = tr.ToStatus_Id
       WHERE o.Right_Object_IsGroup = 0 AND o.Right_Object_IsAction = 0
      UNION ALL
      SELECT o.Right_Object_Id, CONCAT(o.Right_Object_Code, '.REVERT'), 'Откатить статус'
        FROM hubtrade.right_objects o
       WHERE o.Right_Object_Code LIKE 'Doc.%'
         AND o.Right_Object_IsGroup = 0 AND o.Right_Object_IsAction = 0
    ) a
    LEFT JOIN hubtrade.right_objects x ON x.Right_Object_Code = a.Code
   WHERE x.Right_Object_Id IS NULL AND a.Name IS NOT NULL;

  -- Остатки и настройка
  INSERT INTO hubtrade.right_objects
    (Right_Object_ParentId, Right_Object_IsGroup, Right_Object_IsAction, Right_Object_Code, Right_Object_Name)
  SELECT 0, n.IsGroup, 0, n.Code, n.Name
    FROM (SELECT 'WhStock' AS Code, 'Остатки' AS Name, 0 AS IsGroup
          UNION ALL SELECT 'SettingsGroup', 'Настройка', 1) n
    LEFT JOIN hubtrade.right_objects x ON x.Right_Object_Code = n.Code
   WHERE x.Right_Object_Id IS NULL;

  INSERT INTO hubtrade.right_objects
    (Right_Object_ParentId, Right_Object_IsGroup, Right_Object_IsAction, Right_Object_Code, Right_Object_Name)
  SELECT p.Right_Object_Id, 0, n.IsAction, n.Code, n.Name
    FROM (SELECT 'WhStock' AS Parent, 'WhStock.RECALC' AS Code, 'Пересчитать остатки' AS Name, 1 AS IsAction
          UNION ALL SELECT 'SettingsGroup', 'DocumentTypes', 'Типы документов и статусы', 0) n
    JOIN hubtrade.right_objects p ON p.Right_Object_Code = n.Parent
    LEFT JOIN hubtrade.right_objects x ON x.Right_Object_Code = n.Code
   WHERE x.Right_Object_Id IS NULL;

  UPDATE hubtrade.right_objects
     SET Right_Object_IsGroup = 1
   WHERE Right_Object_Code = 'LocalRightsGroup' AND Right_Object_IsGroup = 0;

  -- Пути в дереве
  UPDATE hubtrade.right_objects o
    JOIN (
      WITH RECURSIVE tree AS (
        SELECT r.Right_Object_Id,
               CAST(r.Right_Object_Id AS CHAR(1000)) AS ids,
               CAST(CONCAT(r.Right_Object_Name, '   /  ') AS CHAR(4000)) AS path
          FROM hubtrade.right_objects r
         WHERE IFNULL(r.Right_Object_ParentId, 0) = 0
        UNION ALL
        SELECT c.Right_Object_Id,
               CONCAT(t.ids, ',', c.Right_Object_Id),
               CONCAT(t.path, ' ', c.Right_Object_Name, '   /  ')
          FROM tree t
          JOIN hubtrade.right_objects c ON c.Right_Object_ParentId = t.Right_Object_Id
      )
      SELECT Right_Object_Id, ids, path FROM tree
    ) t ON t.Right_Object_Id = o.Right_Object_Id
     SET o.Right_Object_ParentIds = t.ids,
         o.Right_Object_PathCode = t.path;

  -- Роли. Начальные права ставятся, только если у роли ещё нет новых прав
  INSERT INTO hubtrade.roles (Role_Name)
  SELECT 'Кладовщик' FROM DUAL
   WHERE NOT EXISTS (SELECT 1 FROM hubtrade.roles WHERE Role_Name = 'Кладовщик');

  SELECT MAX(IF(Role_Name = 'Менеджер по продаже', Role_Id, NULL)),
         MAX(IF(Role_Name = 'Кладовщик', Role_Id, NULL)),
         MAX(IF(Role_Name = 'Стандартная роль', Role_Id, NULL))
    INTO v_manager, v_keeper, v_standard
    FROM hubtrade.roles;

  -- Менеджер: заявки и контракты ведёт, остальное смотрит
  IF v_manager IS NOT NULL AND NOT EXISTS (SELECT 1 FROM hubtrade.role_rights rr JOIN hubtrade.right_objects o ON o.Right_Object_Id = rr.Right_Object_Id
                  WHERE rr.Role_Id = v_manager AND o.Right_Object_Code LIKE 'Doc.%') THEN
    INSERT INTO hubtrade.role_rights (Role_Id, Right_Object_Id, Right_Values_Value)
    SELECT v_manager, o.Right_Object_Id,
           IF(SUBSTRING_INDEX(o.Right_Object_Code, '.', 2) IN (
                'Doc.Request_Shipment', 'Doc.Request_Reserve', 'Doc.Request_Input',
                'Doc.ContractSale', 'Doc.ContractPurchase'), 30, 10)
      FROM hubtrade.right_objects o
     WHERE (o.Right_Object_IsAction = 0 AND (o.Right_Object_Code LIKE 'Doc.%' OR o.Right_Object_Code = 'WhStock'))
        OR (o.Right_Object_IsAction = 1 AND o.Right_Object_Code NOT LIKE '%.REVERT'
            AND SUBSTRING_INDEX(o.Right_Object_Code, '.', 2) IN (
                'Doc.Request_Shipment', 'Doc.Request_Reserve', 'Doc.Request_Input',
                'Doc.ContractSale', 'Doc.ContractPurchase'));
  END IF;

  -- Кладовщик: ордера и перемещения исполняет, остальные складские документы смотрит
  IF NOT EXISTS (SELECT 1 FROM hubtrade.role_rights rr JOIN hubtrade.right_objects o ON o.Right_Object_Id = rr.Right_Object_Id
                  WHERE rr.Role_Id = v_keeper AND o.Right_Object_Code LIKE 'Doc.%') THEN
    INSERT INTO hubtrade.role_rights (Role_Id, Right_Object_Id, Right_Values_Value)
    SELECT v_keeper, o.Right_Object_Id,
           IF(SUBSTRING_INDEX(o.Right_Object_Code, '.', 2) IN (
                'Doc.Order_Output', 'Doc.Order_Reserve', 'Doc.Order_Input',
                'Doc.Order_TransferOut', 'Doc.Order_TransferIn', 'Doc.Order_Move'), 30, 10)
      FROM hubtrade.right_objects o
     WHERE (o.Right_Object_IsAction = 0 AND o.Right_Object_Code LIKE 'Doc.%'
            AND o.Right_Object_Code NOT LIKE 'Doc.Contract%')
        OR o.Right_Object_Code = 'WhStock'
        OR (o.Right_Object_IsAction = 1 AND o.Right_Object_Code NOT LIKE '%.REVERT'
            AND SUBSTRING_INDEX(o.Right_Object_Code, '.', 2) IN (
                'Doc.Order_Output', 'Doc.Order_Reserve', 'Doc.Order_Input',
                'Doc.Order_TransferOut', 'Doc.Order_TransferIn', 'Doc.Order_Move'));
  END IF;

  -- Стандартная роль есть у всех, поэтому документов в ней нет: иначе
  -- ограничение по складу и организации ни на кого бы не действовало
  IF v_standard IS NOT NULL AND NOT EXISTS (SELECT 1 FROM hubtrade.role_rights rr JOIN hubtrade.right_objects o ON o.Right_Object_Id = rr.Right_Object_Id
                  WHERE rr.Role_Id = v_standard AND o.Right_Object_Code IN ('SettingsGroup', 'DocumentTypes')) THEN
    INSERT INTO hubtrade.role_rights (Role_Id, Right_Object_Id, Right_Values_Value)
    SELECT v_standard, o.Right_Object_Id, 10
      FROM hubtrade.right_objects o
     WHERE o.Right_Object_Code IN ('SettingsGroup', 'DocumentTypes');
  END IF;

  COMMIT;
END$$
DELIMITER ;
CALL hubtrade.__s63_data();
DROP PROCEDURE hubtrade.__s63_data;

SET SESSION sql_mode = @old_mode;

-- ---------------------------------------------------------------------
-- Проверка
-- ---------------------------------------------------------------------
SELECT 'объекты без родителя в дереве' AS check_name, COUNT(*) AS must_be_0
  FROM hubtrade.right_objects o
  LEFT JOIN hubtrade.right_objects p ON p.Right_Object_Id = o.Right_Object_ParentId
 WHERE IFNULL(o.Right_Object_ParentId, 0) <> 0 AND p.Right_Object_Id IS NULL
UNION ALL
SELECT 'виды документов без действий', COUNT(*)
  FROM hubtrade.right_objects o
 WHERE o.Right_Object_Code LIKE 'Doc.%' AND o.Right_Object_IsGroup = 0 AND o.Right_Object_IsAction = 0
   AND NOT EXISTS (SELECT 1 FROM hubtrade.right_objects a
                    WHERE a.Right_Object_ParentId = o.Right_Object_Id AND a.Right_Object_IsAction = 1
                      AND a.Right_Object_Code NOT LIKE '%.REVERT')
UNION ALL
SELECT 'виды документов, которых нет в дереве прав', 23 - COUNT(*)
  FROM hubtrade.right_objects
 WHERE Right_Object_Code LIKE 'Doc.%' AND Right_Object_IsAction = 0;

SELECT o.Right_Object_PathCode AS object_path, o.Right_Object_Code AS code,
       MAX(IF(r.Role_Name = 'Стандартная роль',    rr.Right_Values_Value, NULL)) AS standard_role,
       MAX(IF(r.Role_Name = 'Менеджер по продаже', rr.Right_Values_Value, NULL)) AS manager,
       MAX(IF(r.Role_Name = 'Кладовщик',           rr.Right_Values_Value, NULL)) AS storekeeper,
       MAX(IF(r.Role_Name = 'Управление правами',  rr.Right_Values_Value, NULL)) AS rights_admin
  FROM hubtrade.right_objects o
  LEFT JOIN hubtrade.role_rights rr ON rr.Right_Object_Id = o.Right_Object_Id
  LEFT JOIN hubtrade.roles r ON r.Role_Id = rr.Role_Id
 GROUP BY o.Right_Object_Id, o.Right_Object_PathCode, o.Right_Object_Code
 ORDER BY o.Right_Object_PathCode;
