-- =====================================================================
-- 50. Копирование используемых объектов из cwatis в hubtrade
-- ---------------------------------------------------------------------
-- Предварительно: схема hubtrade создана (utf8mb4 / utf8mb4_0900_ai_ci),
-- права выданы. В cwatis ничего не меняется.
--
-- 1. 22 таблицы: структура (CREATE TABLE ... LIKE), перевод в
--    utf8mb4_0900_ai_ci, данные, счётчик AUTO_INCREMENT, внешние ключи
--    (ссылки внутри набора — на hubtrade, на global_db/refers — как были),
--    CHECK-ограничения.
-- 2. 64 процедуры и функции с заменой cwatis. -> hubtrade.;
--    sql_mode — как у исходных.
-- 3. global_db.Location_Merge — ссылки на складские таблицы в hubtrade.
-- 4. Проверка: число строк, внешних ключей, процедур.
--
-- Триггеры — отдельным скриптом 50t (после этого скрипта).
-- Повторный запуск: скрипт останавливается, если таблицы в hubtrade уже есть.
-- Выполнять в консоли mysql целиком.
-- =====================================================================

SET NAMES utf8mb4;
USE hubtrade;
SET @ht_installer = 1;
SET @old_fk = @@FOREIGN_KEY_CHECKS;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION information_schema_stats_expiry = 0;
SET @old_mode = @@SESSION.sql_mode;

-- ---------------------------------------------------------------------
-- 1. Таблицы
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS hubtrade.__ht_tables;
CREATE TABLE hubtrade.__ht_tables (t VARCHAR(64) PRIMARY KEY, ord INT NOT NULL);
INSERT INTO hubtrade.__ht_tables (t, ord) VALUES ('documentstatus_base',1),('documenttypes',2),('documentstatuses',3),('documentstatus_transitions',4),('documenttype_status_names',5),('documenttype_transitions',6),('templdocs',7),('contracts',8),('contractlines',9),('contractdocs',10),('contract_status_marks',11),('employees',12),('wh_documents',13),('wh_document_lines',14),('wh_balance_register',15),('whdocument_status_history',16),('right_values',17),('right_objects',18),('roles',19),('right_subjects',20),('role_rights',21),('subject_roles',22);

DROP PROCEDURE IF EXISTS hubtrade.__ht_copy_tables;
DELIMITER $$
CREATE PROCEDURE hubtrade.__ht_copy_tables()
BEGIN
  DECLARE v_done INT DEFAULT FALSE;
  DECLARE v_t VARCHAR(64);
  DECLARE v_ai BIGINT;
  DECLARE v_n INT;
  DECLARE v_name, v_rtab, v_rsch, v_cols, v_rcols, v_upd, v_del VARCHAR(2000);
  DECLARE v_clause TEXT;

  DECLARE cur_t CURSOR FOR SELECT t FROM hubtrade.__ht_tables ORDER BY ord;
  DECLARE cur_fk CURSOR FOR
    SELECT rc.TABLE_NAME, rc.CONSTRAINT_NAME, rc.REFERENCED_TABLE_NAME,
           IF(rc.UNIQUE_CONSTRAINT_SCHEMA = 'cwatis', 'hubtrade', rc.UNIQUE_CONSTRAINT_SCHEMA),
           (SELECT GROUP_CONCAT(CONCAT('`', k.COLUMN_NAME, '`') ORDER BY k.ORDINAL_POSITION)
              FROM information_schema.KEY_COLUMN_USAGE k
             WHERE k.CONSTRAINT_SCHEMA = rc.CONSTRAINT_SCHEMA AND k.TABLE_NAME = rc.TABLE_NAME
               AND k.CONSTRAINT_NAME = rc.CONSTRAINT_NAME),
           (SELECT GROUP_CONCAT(CONCAT('`', k.REFERENCED_COLUMN_NAME, '`') ORDER BY k.ORDINAL_POSITION)
              FROM information_schema.KEY_COLUMN_USAGE k
             WHERE k.CONSTRAINT_SCHEMA = rc.CONSTRAINT_SCHEMA AND k.TABLE_NAME = rc.TABLE_NAME
               AND k.CONSTRAINT_NAME = rc.CONSTRAINT_NAME),
           rc.UPDATE_RULE, rc.DELETE_RULE
      FROM information_schema.REFERENTIAL_CONSTRAINTS rc
      JOIN hubtrade.__ht_tables x ON x.t = rc.TABLE_NAME
     WHERE rc.CONSTRAINT_SCHEMA = 'cwatis'
     ORDER BY x.ord, rc.CONSTRAINT_NAME;
  DECLARE cur_ck CURSOR FOR
    SELECT tc.TABLE_NAME, tc.CONSTRAINT_NAME, cc.CHECK_CLAUSE
      FROM information_schema.TABLE_CONSTRAINTS tc
      JOIN information_schema.CHECK_CONSTRAINTS cc
        ON cc.CONSTRAINT_SCHEMA = tc.CONSTRAINT_SCHEMA AND cc.CONSTRAINT_NAME = tc.CONSTRAINT_NAME
      JOIN hubtrade.__ht_tables x ON x.t = tc.TABLE_NAME
     WHERE tc.TABLE_SCHEMA = 'cwatis' AND tc.CONSTRAINT_TYPE = 'CHECK';
  DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = TRUE;

  -- защита от повторного запуска
  SELECT COUNT(*) INTO v_n
    FROM information_schema.TABLES s JOIN hubtrade.__ht_tables x ON x.t = s.TABLE_NAME
   WHERE s.TABLE_SCHEMA = 'hubtrade';
  IF v_n > 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'В hubtrade уже есть таблицы из списка: скрипт 50 уже выполнялся';
  END IF;

  -- ссылки на таблицы cwatis вне списка недопустимы
  SELECT COUNT(*) INTO v_n
    FROM information_schema.REFERENTIAL_CONSTRAINTS rc
    JOIN hubtrade.__ht_tables x ON x.t = rc.TABLE_NAME
   WHERE rc.CONSTRAINT_SCHEMA = 'cwatis' AND rc.UNIQUE_CONSTRAINT_SCHEMA = 'cwatis'
     AND rc.REFERENCED_TABLE_NAME NOT IN (SELECT t FROM hubtrade.__ht_tables);
  IF v_n > 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Есть внешний ключ на таблицу cwatis вне списка копирования';
  END IF;

  -- структура, кодировка, данные, счётчик
  OPEN cur_t;
  l_t: LOOP
    SET v_done = FALSE;
    FETCH cur_t INTO v_t;
    IF v_done THEN LEAVE l_t; END IF;

    SET @s = CONCAT('CREATE TABLE hubtrade.`', v_t, '` LIKE cwatis.`', v_t, '`');
    PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;

    SET @s = CONCAT('ALTER TABLE hubtrade.`', v_t, '` CONVERT TO CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci');
    PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;

    SET @s = CONCAT('INSERT INTO hubtrade.`', v_t, '` SELECT * FROM cwatis.`', v_t, '`');
    PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;

    SET v_ai = (SELECT AUTO_INCREMENT FROM information_schema.TABLES
                 WHERE TABLE_SCHEMA = 'cwatis' AND TABLE_NAME = v_t);
    IF v_ai IS NOT NULL THEN
      SET @s = CONCAT('ALTER TABLE hubtrade.`', v_t, '` AUTO_INCREMENT = ', v_ai);
      PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;
    END IF;
  END LOOP;
  CLOSE cur_t;

  -- внешние ключи
  SET v_done = FALSE;
  OPEN cur_fk;
  l_fk: LOOP
    SET v_done = FALSE;
    FETCH cur_fk INTO v_t, v_name, v_rtab, v_rsch, v_cols, v_rcols, v_upd, v_del;
    IF v_done THEN LEAVE l_fk; END IF;
    SET @s = CONCAT('ALTER TABLE hubtrade.`', v_t, '` ADD CONSTRAINT `', v_name, '` FOREIGN KEY (', v_cols,
                    ') REFERENCES `', v_rsch, '`.`', v_rtab, '` (', v_rcols, ') ON UPDATE ', v_upd, ' ON DELETE ', v_del);
    PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;
  END LOOP;
  CLOSE cur_fk;

  -- CHECK-ограничения: исходные имена
  SET v_done = FALSE;
  OPEN cur_ck;
  l_ck: LOOP
    SET v_done = FALSE;
    FETCH cur_ck INTO v_t, v_name, v_clause;
    IF v_done THEN LEAVE l_ck; END IF;
    -- LIKE переносит CHECK под своим именем: возвращаем исходное имя
    SET v_rtab = (SELECT tc2.CONSTRAINT_NAME
                    FROM information_schema.TABLE_CONSTRAINTS tc2
                    JOIN information_schema.CHECK_CONSTRAINTS cc2
                      ON cc2.CONSTRAINT_SCHEMA = tc2.CONSTRAINT_SCHEMA AND cc2.CONSTRAINT_NAME = tc2.CONSTRAINT_NAME
                   WHERE tc2.TABLE_SCHEMA = 'hubtrade' AND tc2.TABLE_NAME = v_t
                     AND tc2.CONSTRAINT_TYPE = 'CHECK' AND cc2.CHECK_CLAUSE = v_clause
                   LIMIT 1);
    IF v_rtab IS NULL OR v_rtab <> v_name THEN
      IF v_rtab IS NOT NULL THEN
        SET @s = CONCAT('ALTER TABLE hubtrade.`', v_t, '` DROP CHECK `', v_rtab, '`');
        PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;
      END IF;
      SET @s = CONCAT('ALTER TABLE hubtrade.`', v_t, '` ADD CONSTRAINT `', v_name, '` CHECK ', v_clause);
      PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;
    END IF;
  END LOOP;
  CLOSE cur_ck;
END$$
DELIMITER ;

CALL hubtrade.__ht_copy_tables();
DROP PROCEDURE hubtrade.__ht_copy_tables;

-- ---------------------------------------------------------------------
-- 2. Процедуры и функции
-- ---------------------------------------------------------------------

SET SESSION sql_mode = '';

DROP PROCEDURE IF EXISTS hubtrade.`AddSubject`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`AddSubject`(IN _Id int)
BEGIN
  DECLARE _AddedSubject int;

  INSERT INTO right_subjects (Subject_Id, Subject_UserId, Subject_IsAdmin)
    VALUES (NULL, _Id, 0);

  SET _AddedSubject = LAST_INSERT_ID();

  -- Добавление ролей по умолчанию
  IF EXISTS (SELECT
        *
      FROM roles
      WHERE Role_Default = 1) THEN
    INSERT INTO subject_roles
    SET Role_Id = (SELECT
            Role_Id
          FROM roles
          WHERE Role_Default = 1 LIMIT 1),
        Right_Subject_Id = _AddedSubject;
  END IF;

  -- Возвращение добавленной модели
  SELECT
    s.Subject_Id,
    ms.MCODE_SUBJ,
    mu.UserAbbrev,
    s.Subject_IsAdmin
  FROM right_subjects s
    LEFT JOIN subject_roles sr
      ON sr.Right_Subject_Id = s.Subject_Id
    LEFT JOIN refers.m_user mu
      ON mu.UserId = _Id
    LEFT JOIN global_db.m_subject ms
      ON ms.ID_M_SUBJ = mu.ID_M_SUBJ
  WHERE s.Subject_Id = _AddedSubject;
END$$
DELIMITER ;

DROP FUNCTION IF EXISTS hubtrade.`CanDeleteRole`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`CanDeleteRole`(_Id int) RETURNS tinyint(1)
    NOT DETERMINISTIC
    CONTAINS SQL
    SQL SECURITY DEFINER
begin
	
	declare can_delete TINYINT(1);
	
	select IF(Role_Checked = 1 or Role_Approved = 1, 1, 0)
	into can_delete
	from roles r
	where Role_Id = _Id;
	
	return !can_delete;
	
END$$
DELIMITER ;

DROP FUNCTION IF EXISTS hubtrade.`CanDeleteSubject`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`CanDeleteSubject`(_Id int) RETURNS tinyint(1)
    NOT DETERMINISTIC
    CONTAINS SQL
    SQL SECURITY DEFINER
begin
	
	declare is_admin tinyint(1);
	declare admins_count int default 0;
	declare not_found tinyint(1) default 0;
	
	declare continue HANDLER for not found SET not_found = 1;

	select Subject_IsAdmin
    	into is_admin
    	from right_subjects
   	where Subject_Id = _Id
   	limit 1;
	
	IF not_found THEN
    	RETURN 0;
  	END IF;
	
  	IF IFNULL(is_admin, 0) = 0 THEN
    	RETURN 1;
  	END IF;

  	select COUNT(*)
    	into admins_count
    	from right_subjects
   	where Subject_IsAdmin = 1
     	and Subject_Id <> _Id;

  RETURN (admins_count >= 1);
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`EditRoleRight`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`EditRoleRight`(IN _RoleId int, IN _RightId int, IN _CheckValue tinyint(1), IN _ApproveValue tinyint(1), IN _Value int)
BEGIN
  DECLARE _Ids varchar(1000);

  -- Обновляем указанную запись
  IF _Value != 0
    OR _CheckValue
    OR _ApproveValue THEN

    INSERT INTO role_rights
    SET Role_Id = _RoleId,
        Right_Object_Id = _RightId,
        Role_Right_CheckValue = _CheckValue,
        Role_Right_ApproveValue = _ApproveValue,
        Right_Values_Value = _Value ON DUPLICATE KEY UPDATE Role_Right_CheckValue = _CheckValue,
    Role_Right_ApproveValue = _ApproveValue, Right_Values_Value = _Value;
  ELSE
    DELETE
      FROM role_rights
    WHERE Role_Id = _RoleId
      AND Right_Object_Id = _RightId;
  END IF;

  -- Получаем текущее значение объекта роли.    
  SELECT
    ro.Right_Object_ParentIds INTO _Ids
  FROM right_objects ro
  WHERE ro.Right_Object_Id = _RightId;

  -- Если у объекта права есть потомки, добавляем или обновляем их значения
  INSERT INTO role_rights (Role_Id, Right_Object_Id, Right_Values_Value, Role_Right_CheckValue, Role_Right_ApproveValue)
    SELECT
      _RoleId,
      ro.Right_Object_Id,
      _Value,
      0,
      0
    FROM right_objects ro
    WHERE ro.Right_Object_ParentIds LIKE CONCAT(_Ids, '%') ON DUPLICATE KEY UPDATE Right_Values_Value = _Value;

END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`GetRightValue`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`GetRightValue`(IN _SubjectId int, IN _ObjectName varchar(255))
BEGIN
  declare is_admin TINYINT(1) default 0;
	declare object_exists TINYINT(1) default 0;
	declare max_value int default 0;
	
	select exists( select * from right_objects ro where Right_Object_Code = _ObjectName ) into object_exists;
	
	if object_exists = 1 then
		
		select Subject_IsAdmin into is_admin from right_subjects where Subject_Id = _SubjectId;
		
	
		if is_admin then
		
			select max(Right_Values_Value) into max_value from right_values;
			
			select 
				max_value as Value,
				1 as CanCheck,
				1 as CanApprove,
				1 as IsAdmin;
		
		else 
		
			select
			    IFNULL(max(rr.Right_Values_Value), 0) AS Value,
			    IFNULL(max(rr.Role_Right_CheckValue), 0) AS CanCheck,
			    IFNULL(max(rr.Role_Right_ApproveValue), 0) AS CanApprove,
			    IFNULL(rs.Subject_IsAdmin, 0) as IsAdmin
			  from subject_roles sr
			    left join roles r
			      on sr.Role_Id = r.Role_Id
			    left join role_rights rr
			      on rr.Role_Id = r.Role_Id
			    left join right_objects ro
			      on ro.Right_Object_Id = rr.Right_Object_Id
			    left join right_subjects rs
			      on rs.Subject_Id = _SubjectId
			  where sr.Right_Subject_Id = _SubjectId and ro.Right_Object_Code = _ObjectName;
		
		end if;
	
	else
	
		select 
				NULL as Value,
				NULL as CanCheck,
				NULL as CanApprove,
				NULL as IsAdmin;
	
	end if;
END$$
DELIMITER ;

DROP FUNCTION IF EXISTS hubtrade.`GetSubjectId`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`GetSubjectId`(_UserId int) RETURNS int
    NOT DETERMINISTIC
    CONTAINS SQL
    SQL SECURITY DEFINER
BEGIN
  DECLARE SubjectId int DEFAULT 0;

  SELECT
    rs.Subject_Id INTO SubjectId
  FROM right_subjects rs
  WHERE rs.Subject_UserId = _UserId;

  RETURN SubjectId;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`GetSubjects`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`GetSubjects`()
BEGIN
  SELECT
    s.Subject_Id,
    ms.MCODE_SUBJ,
    mu.UserAbbrev,
    s.Subject_IsAdmin
  FROM right_subjects s
    LEFT JOIN subject_roles sr
      ON sr.Right_Subject_Id = s.Subject_Id
    LEFT JOIN refers.m_user mu
      ON mu.UserId = s.Subject_UserId
    LEFT JOIN global_db.m_subject ms
      ON ms.ID_M_SUBJ = mu.ID_M_SUBJ
  GROUP BY  ms.MCODE_SUBJ
            ORDER BY  ms.MCODE_SUBJ;

END$$
DELIMITER ;

SET SESSION sql_mode = 'STRICT_TRANS_TABLES';

DROP PROCEDURE IF EXISTS hubtrade.`Contract_Tree_Get`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Contract_Tree_Get`(
	in _Start DATE, 
	in _End DATE, 
	in _WithAgreement bool, 
	in _BuyerId int,
	in _SellerId int
)
begin
	
	WITH RECURSIVE contract_tree AS (
		-- Базовый уровень: корневые контракты (contract_rootid IS NULL)
		SELECT 
			c.contract_id AS node_id,
			c.contract_rootid AS parent_id,
			c.contract_date,
			c.contract_number,
			c.contract_DocName,
			c.contract_BuyerId, 
			c.contract_BuyerName, 
			c.contract_SellerId, 
			c.contract_SellerName,
			c.DocumentType_Id, 
			dt.DocumentType_Code,
			dt.DocumentType_Name,
			dt.DocumentType_Form,
			dt.IsContract,
			c.CurrencyId,
			cu.Abbrev,
			c.sum, 
			c.amount, 
			c.sumvat,
			c.contract_consigneeId, 
			c.contract_consigneeName,
			c.contract_shipperId, 
			c.contract_shipperName,
			c.contract_data, 
			c.ProjectTypes,
			0 AS tree_level,
			c.contract_id AS root_id,
			c.contract_date AS root_date,
			CAST(c.contract_id AS CHAR(1000)) AS path
		FROM hubtrade.contracts c
		LEFT JOIN hubtrade.DocumentTypes dt ON c.DocumentType_Id = dt.DocumentType_Id
		LEFT JOIN global_db.rfr_currency cu ON cu.CurrencyId = c.CurrencyId
		WHERE c.contract_rootid IS NULL
			AND c.contract_Date >= _Start 
			AND c.contract_Date <= _End
		
		UNION ALL
		
		-- Рекурсивный уровень: дочерние документы
		SELECT 
			c.contract_id AS node_id,
			c.contract_rootid AS parent_id,
			c.contract_date,
			c.contract_number,
			c.contract_DocName,
			c.contract_BuyerId, 
			c.contract_BuyerName, 
			c.contract_SellerId, 
			c.contract_SellerName,
			c.DocumentType_Id, 
			dt.DocumentType_Code,
			dt.DocumentType_Name,
			dt.DocumentType_Form,
			dt.IsContract,
			c.CurrencyId,
			cu.Abbrev,
			c.sum, 
			c.amount, 
			c.sumvat,
			c.contract_consigneeId, 
			c.contract_consigneeName,
			c.contract_shipperId, 
			c.contract_shipperName,
			c.contract_data, 
			c.ProjectTypes,
			ct.tree_level + 1 AS tree_level,
			ct.root_id,
			ct.root_date,
			CONCAT(ct.path, '/', c.contract_id) AS path
		FROM contract_tree ct
		INNER JOIN hubtrade.contracts c ON c.contract_rootid = ct.node_id
		LEFT JOIN hubtrade.DocumentTypes dt ON c.DocumentType_Id = dt.DocumentType_Id
		LEFT JOIN global_db.rfr_currency cu ON cu.CurrencyId = c.CurrencyId
		WHERE ct.tree_level < 10
	),
	-- Определяем типы документов
	typed_tree AS (
		SELECT 
			ct.*,
			CASE 
				-- 1. frame_root: IsContract = false, корневой, есть дети
				WHEN ct.IsContract = 0 
					AND ct.tree_level = 0 
					AND EXISTS (SELECT 1 FROM contract_tree ct2 WHERE ct2.parent_id = ct.node_id)
				THEN 'frame_root'
				
				-- 2. first_contract: IsContract = true, есть дети (независимо от уровня)
				WHEN ct.IsContract = 1 
					AND EXISTS (SELECT 1 FROM contract_tree ct2 WHERE ct2.parent_id = ct.node_id)
				THEN 'first_contract'
				
				-- 3. agreement: есть родитель, который является first_contract
				WHEN ct.parent_id IS NOT NULL 
					AND EXISTS (
						SELECT 1 FROM contract_tree ct2 
						WHERE ct2.node_id = ct.parent_id 
							AND ct2.IsContract = 1
							AND EXISTS (SELECT 1 FROM contract_tree ct3 WHERE ct3.parent_id = ct2.node_id)
					)
				THEN 'agreement'
				
				-- 4. contract_without_agreements: нет детей
				WHEN NOT EXISTS (SELECT 1 FROM contract_tree ct2 WHERE ct2.parent_id = ct.node_id)
				THEN 'contract_without_agreements'
				
				-- 5. Если ничего не подошло
				ELSE 'contract_without_agreements'
			END AS node_type
		FROM contract_tree ct
	),
	-- Находим последнее допсоглашение (agreement) для каждого first_contract
	last_agreements AS (
		SELECT 
			td1.node_id AS first_contract_id,
			td1.root_id,
			td1.root_date,
			td1.parent_id AS first_parent_id,
			td1.contract_date AS first_contract_date,
			td1.contract_number AS first_contract_number,
			td1.contract_DocName AS first_contract_DocName,
			td1.contract_BuyerId AS first_BuyerId,
			td1.contract_BuyerName AS first_BuyerName,
			td1.contract_SellerId AS first_SellerId,
			td1.contract_SellerName AS first_SellerName,
			td1.DocumentType_Id AS first_DocumentType_Id,
			td1.DocumentType_Code AS first_DocumentType_Code,
			td1.DocumentType_Name AS first_DocumentType_Name,
			td1.DocumentType_Form AS first_DocumentType_Form,
			td1.IsContract AS first_IsContract,
			td1.CurrencyId AS first_CurrencyId,
			td1.Abbrev AS first_Abbrev,
			td1.sum AS first_sum,
			td1.amount AS first_amount,
			td1.sumvat AS first_sumvat,
			td1.contract_consigneeId AS first_consigneeId,
			td1.contract_consigneeName AS first_consigneeName,
			td1.contract_shipperId AS first_shipperId,
			td1.contract_shipperName AS first_shipperName,
			td1.contract_data AS first_contract_data,
			td1.ProjectTypes AS first_ProjectTypes,
			td1.path AS first_path,
			td1.tree_level AS first_tree_level,
			MAX(td2.contract_date) AS last_agreement_date,
			(SELECT td3.node_id 
			 FROM typed_tree td3 
			 WHERE td3.root_id = td1.root_id 
			   AND td3.node_type = 'agreement'
			   AND td3.parent_id = td1.node_id
			 ORDER BY td3.contract_date DESC, td3.node_id DESC 
			 LIMIT 1) AS last_agreement_id,
			-- Данные последнего допсоглашения для суммы
			(SELECT td3.sum 
			 FROM typed_tree td3 
			 WHERE td3.root_id = td1.root_id 
			   AND td3.node_type = 'agreement'
			   AND td3.parent_id = td1.node_id
			 ORDER BY td3.contract_date DESC, td3.node_id DESC 
			 LIMIT 1) AS last_agreement_sum,
			(SELECT td3.amount 
			 FROM typed_tree td3 
			 WHERE td3.root_id = td1.root_id 
			   AND td3.node_type = 'agreement'
			   AND td3.parent_id = td1.node_id
			 ORDER BY td3.contract_date DESC, td3.node_id DESC 
			 LIMIT 1) AS last_agreement_amount,
			(SELECT td3.sumvat 
			 FROM typed_tree td3 
			 WHERE td3.root_id = td1.root_id 
			   AND td3.node_type = 'agreement'
			   AND td3.parent_id = td1.node_id
			 ORDER BY td3.contract_date DESC, td3.node_id DESC 
			 LIMIT 1) AS last_agreement_sumvat
		FROM typed_tree td1
		INNER JOIN typed_tree td2 ON td1.root_id = td2.root_id
		where 1 = 1 
			and td1.node_type = 'first_contract'
			AND td2.node_type = 'agreement'
			AND td2.parent_id = td1.node_id
		GROUP BY td1.node_id, td1.root_id, td1.root_date,
			td1.parent_id,
			td1.contract_date, td1.contract_number,
			td1.contract_DocName,
			td1.contract_BuyerId, td1.contract_BuyerName,
			td1.contract_SellerId, td1.contract_SellerName,
			td1.DocumentType_Id, td1.DocumentType_Code,
			td1.DocumentType_Name, td1.DocumentType_Form,
			td1.IsContract, td1.CurrencyId, td1.Abbrev,
			td1.sum, td1.amount, td1.sumvat,
			td1.contract_consigneeId, td1.contract_consigneeName,
			td1.contract_shipperId, td1.contract_shipperName,
			td1.contract_data, td1.ProjectTypes,
			td1.path, td1.tree_level
	),
	expanded AS (
		-- 1. FRAME_ROOT - рамочные контракты
		SELECT 
			td.node_id * 1000 + 1 AS node_id,
			NULL AS parent_node_id,
			0 AS tree_level,
			td.root_id AS root_group_id,
			td.root_date,
			'frame_root' AS node_type,
			td.node_id AS contract_id,
			td.parent_id AS contract_rootid,
			td.contract_date,
			td.contract_number,
			td.contract_DocName,
			td.contract_BuyerId, 
			td.contract_BuyerName, 
			td.contract_SellerId, 
			td.contract_SellerName,
			td.DocumentType_Id,
			td.DocumentType_Code,
			td.DocumentType_Name,
			td.DocumentType_Form,
			td.IsContract,
			td.CurrencyId,
			td.Abbrev,
			td.sum, 
			td.amount, 
			td.sumvat,
			td.contract_consigneeId, 
			td.contract_consigneeName,
			td.contract_shipperId, 
			td.contract_shipperName,
			td.contract_data, 
			td.ProjectTypes,
			td.path,
			td.tree_level AS original_level,
			td.root_id AS sort_id,
			td.contract_date AS sort_date
		FROM typed_tree td
		WHERE 1 = 1 
			and td.node_type = 'frame_root'
--			AND _WithAgreement = 1
		
		UNION ALL
		
		-- 2. ROOT - последнее допсоглашение с данными first_contract
		SELECT 
			la.last_agreement_id * 1000 + 2 AS node_id,
			CASE 
				-- Если first_contract имеет родителя (рамочный контракт)
				WHEN la.first_parent_id IS NOT NULL 
					AND EXISTS (SELECT 1 FROM typed_tree td WHERE td.node_id = la.first_parent_id AND td.node_type = 'frame_root')
				THEN la.first_parent_id * 1000 + 1
				-- Если first_contract не имеет родителя (корневой)
				ELSE NULL
			END AS parent_node_id,
			1 AS tree_level,
			la.root_id AS root_group_id,
			la.root_date,
			'root' AS node_type,
			la.last_agreement_id AS contract_id,
			la.first_contract_id AS contract_rootid,
			la.first_contract_date AS contract_date,
			la.first_contract_number AS contract_number,
			la.first_contract_DocName AS contract_DocName,
			la.first_BuyerId AS contract_BuyerId,
			la.first_BuyerName AS contract_BuyerName,
			la.first_SellerId AS contract_SellerId,
			la.first_SellerName AS contract_SellerName,
			la.first_DocumentType_Id AS DocumentType_Id,
			la.first_DocumentType_Code AS DocumentType_Code,
			la.first_DocumentType_Name AS DocumentType_Name,
			la.first_DocumentType_Form AS DocumentType_Form,
			la.first_IsContract AS IsContract,
			la.first_CurrencyId AS CurrencyId,
			la.first_Abbrev AS Abbrev,
			-- Сумма из последнего допсоглашения
			la.last_agreement_sum AS sum,
			la.last_agreement_amount AS amount,
			la.last_agreement_sumvat AS sumvat,
			la.first_consigneeId AS contract_consigneeId,
			la.first_consigneeName AS contract_consigneeName,
			la.first_shipperId AS contract_shipperId,
			la.first_shipperName AS contract_shipperName,
			la.first_contract_data AS contract_data,
			la.first_ProjectTypes AS ProjectTypes,
			la.first_path AS path,
			la.first_tree_level AS original_level,
			la.root_id AS sort_id,
			la.last_agreement_date AS sort_date
		FROM last_agreements la
		WHERE 1 = 1
--			and _WithAgreement = 1
			AND la.last_agreement_id IS NOT NULL
		
		UNION ALL
		
		-- 3. AGREEMENT - все допсоглашения (tree_level = 2, как у first_contract)
		SELECT 
			td.node_id * 1000 + 3 AS node_id,
			la.last_agreement_id * 1000 + 2 AS parent_node_id,
			2 AS tree_level,  -- Исправлено: теперь 2, как у first_contract
			td.root_id AS root_group_id,
			td.root_date,
			'agreement' AS node_type,
			td.node_id AS contract_id,
			td.parent_id AS contract_rootid,
			td.contract_date,
			td.contract_number,
			td.contract_DocName,
			td.contract_BuyerId, 
			td.contract_BuyerName, 
			td.contract_SellerId, 
			td.contract_SellerName,
			td.DocumentType_Id,
			td.DocumentType_Code,
			td.DocumentType_Name,
			td.DocumentType_Form,
			td.IsContract,
			td.CurrencyId,
			td.Abbrev,
			td.sum, 
			td.amount, 
			td.sumvat,
			td.contract_consigneeId, 
			td.contract_consigneeName,
			td.contract_shipperId, 
			td.contract_shipperName,
			td.contract_data, 
			td.ProjectTypes,
			td.path,
			td.tree_level AS original_level,
			td.root_id AS sort_id,
			td.contract_date AS sort_date
		FROM typed_tree td
		INNER JOIN last_agreements la ON td.root_id = la.root_id AND td.parent_id = la.first_contract_id
		WHERE 1 = 1
			and td.node_type = 'agreement'
--			AND _WithAgreement = 1
		
		UNION ALL
		
		-- 4. FIRST_CONTRACT - самостоятельный контракт (tree_level = 2)
		SELECT 
			td.node_id * 1000 + 4 AS node_id,
			la.last_agreement_id * 1000 + 2 AS parent_node_id,
			2 AS tree_level,  -- Исправлено: теперь 2
			td.root_id AS root_group_id,
			td.root_date,
			'first_contract' AS node_type,
			td.node_id AS contract_id,
			td.parent_id AS contract_rootid,
			td.contract_date,
			td.contract_number,
			td.contract_DocName,
			td.contract_BuyerId, 
			td.contract_BuyerName, 
			td.contract_SellerId, 
			td.contract_SellerName,
			td.DocumentType_Id,
			td.DocumentType_Code,
			td.DocumentType_Name,
			td.DocumentType_Form,
			td.IsContract,
			td.CurrencyId,
			td.Abbrev,
			td.sum, 
			td.amount, 
			td.sumvat,
			td.contract_consigneeId, 
			td.contract_consigneeName,
			td.contract_shipperId, 
			td.contract_shipperName,
			td.contract_data, 
			td.ProjectTypes,
			td.path,
			td.tree_level AS original_level,
			td.root_id AS sort_id,
			td.contract_date AS sort_date
		FROM typed_tree td
		INNER JOIN last_agreements la ON td.node_id = la.first_contract_id
		WHERE 1 = 1
			and td.node_type = 'first_contract'
--			AND _WithAgreement = 1
		
		UNION ALL
		
		-- 5. CONTRACT_WITHOUT_AGREEMENTS - документы без детей
		SELECT 
			td.node_id * 1000 + 5 AS node_id,
			CASE 
				WHEN td.parent_id IS NOT NULL THEN td.parent_id * 1000 + 1
				ELSE NULL
			END AS parent_node_id,
			CASE 
				WHEN td.parent_id IS NOT NULL THEN 1
				ELSE 0
			END AS tree_level,
			td.root_id AS root_group_id,
			td.root_date,
			'contract_without_agreements' AS node_type,
			td.node_id AS contract_id,
			td.parent_id AS contract_rootid,
			td.contract_date,
			td.contract_number,
			td.contract_DocName,
			td.contract_BuyerId, 
			td.contract_BuyerName, 
			td.contract_SellerId, 
			td.contract_SellerName,
			td.DocumentType_Id,
			td.DocumentType_Code,
			td.DocumentType_Name,
			td.DocumentType_Form,
			td.IsContract,
			td.CurrencyId,
			td.Abbrev,
			td.sum, 
			td.amount, 
			td.sumvat,
			td.contract_consigneeId, 
			td.contract_consigneeName,
			td.contract_shipperId, 
			td.contract_shipperName,
			td.contract_data, 
			td.ProjectTypes,
			td.path,
			td.tree_level AS original_level,
			CASE 
				WHEN td.parent_id IS NOT NULL THEN td.parent_id
				ELSE td.node_id
			END AS sort_id,
			td.contract_date AS sort_date
		FROM typed_tree td
		where 1= 1
			and td.node_type = 'contract_without_agreements'
--			AND _WithAgreement = 1
	)
	SELECT 
		node_id,
		parent_node_id,
		tree_level,
		node_type,
		root_group_id,
		root_date,
		sort_id,
		sort_date,
		path,
		original_level,
		contract_id,
		contract_rootid,
		contract_date,
		contract_number,
		contract_DocName,
		contract_BuyerId, 
		contract_BuyerName, 
		contract_SellerId, 
		contract_SellerName,
		DocumentType_Id,
		DocumentType_Code,
		DocumentType_Name,
		DocumentType_Form,
		IsContract,
		CurrencyId,
		Abbrev,
		sum, 
		amount, 
		sumvat,
		contract_consigneeId, 
		contract_consigneeName,
		contract_shipperId, 
		contract_shipperName,
		contract_data, 
		ProjectTypes
	FROM expanded
	where 1 = 1
		and (_WithAgreement = 1 or node_type in ('contract_without_agreements', 'frame_root', 'root'))
		and (ifnull(_BuyerId, 0) = 0 or _BuyerId = contract_BuyerId)
		and (ifnull(_SellerId, 0) = 0 or _SellerId = contract_SellerId)
	ORDER BY 
		root_date DESC,
		sort_id,
		tree_level,
		sort_date DESC;
	
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`DocStatus_Create`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocStatus_Create`(
  IN  p_type_id INT,
  IN  p_code    VARCHAR(30),
  IN  p_name    VARCHAR(100),
  IN  p_short   VARCHAR(20),
  IN  p_order   INT,
  OUT p_id      INT)
begin
-- =====================================================================
-- Добавление статуса типу документа одной транзакцией.
--   * p_code пустой — небазовый статус (без кода, только для показа).
--     Иначе код должен быть в documentstatus_base и не повторяться у типа.
--   * p_order = 0 или NULL: для базового — порядок из справочника, если
--     он свободен, иначе следующий после максимального (+10).
--     Порядок уникален в пределах типа.
--   * Базовый статус копируется во все подчинённые типы, где такого кода
--     ещё нет (порядок тот же, если свободен, иначе после максимального).
--     Небазовый статус в подчинённые типы не копируется.
--     Переходы для нового статуса не создаются — их задают отдельно.
--   * Родитель (Parent_Status_Id) базового статуса — статус того же типа
--     с кодом documentstatus_base.Parent_Code. Статусы типа и подтипов,
--     чьим родителем по справочнику является новый код и у которых
--     родитель ещё не задан, получают новый статус родителем.
--     У небазового статуса родителя нет.
-- Результат: OUT p_id и одна строка — статус (s.*, IsBase).
-- Используется: DocumentStatusRepository.CreateAsync
-- =====================================================================
  DECLARE v_dummy INT;
  DECLARE v_code  VARCHAR(30);
  DECLARE v_order INT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  SET v_code = NULLIF(TRIM(p_code), '');
  IF COALESCE(TRIM(p_name), '') = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Укажите наименование статуса';
  END IF;
  IF v_code IS NOT NULL
     AND NOT EXISTS (SELECT 1 FROM hubtrade.documentstatus_base WHERE DocumentStatus_Code = v_code) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Такого кода нет среди базовых статусов';
  END IF;

  START TRANSACTION;
  -- блокируем тип: поддерево не изменится, пока копируем статус
  SET v_dummy = (SELECT DocumentType_Id FROM hubtrade.documenttypes
                  WHERE DocumentType_Id = p_type_id FOR UPDATE);
  IF v_dummy IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Тип документа не найден';
  END IF;
  IF v_code IS NOT NULL AND EXISTS (SELECT 1 FROM hubtrade.documentstatuses
                                     WHERE DocumentType_id = p_type_id AND DocumentStatus_Code = v_code) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Статус с таким кодом уже есть у этого типа документа';
  END IF;

  SET v_order = NULLIF(p_order, 0);
  IF v_order IS NULL AND v_code IS NOT NULL THEN
    SET v_order = (SELECT DocumentStatus_Order FROM hubtrade.documentstatus_base WHERE DocumentStatus_Code = v_code);
    IF EXISTS (SELECT 1 FROM hubtrade.documentstatuses
                WHERE DocumentType_id = p_type_id AND DocumentStatus_Order = v_order) THEN
      SET v_order = NULL;
    END IF;
  END IF;
  IF v_order IS NULL THEN
    SET v_order = (SELECT COALESCE(MAX(DocumentStatus_Order), 0) + 10
                     FROM hubtrade.documentstatuses WHERE DocumentType_id = p_type_id);
  ELSEIF EXISTS (SELECT 1 FROM hubtrade.documentstatuses
                  WHERE DocumentType_id = p_type_id AND DocumentStatus_Order = v_order) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'У типа уже есть статус с таким порядком';
  END IF;

  INSERT INTO hubtrade.documentstatuses
    (DocumentType_id, DocumentStatus_Code, DocumentStatus_Name, DocumentStatus_Short, DocumentStatus_Order)
  VALUES
    (p_type_id, v_code, TRIM(p_name), NULLIF(TRIM(p_short), ''), v_order);
  SET p_id = LAST_INSERT_ID();

  IF v_code IS NOT NULL THEN
    -- базовый статус — копия во все подчинённые типы, где такого кода ещё нет
    INSERT INTO hubtrade.documentstatuses
      (DocumentType_id, DocumentStatus_Code, DocumentStatus_Name, DocumentStatus_Short, DocumentStatus_Order)
    WITH RECURSIVE sub AS (
      SELECT DocumentType_Id AS id FROM hubtrade.documenttypes WHERE ParentId = p_type_id
      UNION ALL
      SELECT c.DocumentType_Id FROM hubtrade.documenttypes c JOIN sub ON c.ParentId = sub.id
    )
    SELECT sub.id, v_code, TRIM(p_name), NULLIF(TRIM(p_short), ''),
           IF(EXISTS (SELECT 1 FROM hubtrade.documentstatuses o
                       WHERE o.DocumentType_id = sub.id AND o.DocumentStatus_Order = v_order),
              (SELECT MAX(o.DocumentStatus_Order) + 10 FROM hubtrade.documentstatuses o
                WHERE o.DocumentType_id = sub.id),
              v_order)
      FROM sub
     WHERE NOT EXISTS (SELECT 1 FROM hubtrade.documentstatuses x
                        WHERE x.DocumentType_id = sub.id AND x.DocumentStatus_Code = v_code);

    -- родители по справочнику у статусов типа и подтипов, где родитель не задан
    UPDATE hubtrade.documentstatuses s
      JOIN (WITH RECURSIVE sub AS (
              SELECT p_type_id AS id
              UNION ALL
              SELECT c.DocumentType_Id FROM hubtrade.documenttypes c JOIN sub ON c.ParentId = sub.id
            )
            SELECT id FROM sub) t ON t.id = s.DocumentType_id
      JOIN hubtrade.documentstatus_base b ON b.DocumentStatus_Code = s.DocumentStatus_Code
      JOIN hubtrade.documentstatuses p    ON p.DocumentType_id = s.DocumentType_id
                                       AND p.DocumentStatus_Code = b.Parent_Code
       SET s.Parent_Status_Id = p.DocumentStatus_Id
     WHERE s.Parent_Status_Id IS NULL
       AND (s.DocumentStatus_Code = v_code OR b.Parent_Code = v_code);
  END IF;
  COMMIT;

  SELECT s.*, (s.DocumentStatus_Code IS NOT NULL) AS IsBase
    FROM hubtrade.documentstatuses s
   WHERE s.DocumentStatus_Id = p_id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`DocStatus_Delete`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocStatus_Delete`(
  IN p_ids TEXT)
begin
-- ---------------------------------------------------------------------
-- Удаление статусов по списку Id одним запросом.
--   p_ids — Id через запятую: '67,68'.
--   * Удаляется статус только этого типа: копии у подчинённых типов
--     независимы и остаются.
--   * Переходы из статуса и в него удаляются вместе с ним (CASCADE).
--   * Пустые отметки статуса (status_date IS NULL) удаляются: строки
--     отметки может не быть, это значит «не установлен».
--   * Не удаляется статус, который является родителем другого статуса.
--   * Не удаляется (его пропускает DELETE IGNORE, внешние ключи) статус,
--     который стоит у документов или установлен в их отметках.
--   * Id, которых нет в базе, считаются удалёнными.
-- Результат: DocumentStatus_Id неудалённых статусов.
-- Используется: DocumentStatusRepository.DeleteIdsAsync
-- ---------------------------------------------------------------------
  DECLARE v_ids  TEXT DEFAULT REPLACE(IFNULL(p_ids, ''), ' ', '');
  DECLARE v_free TEXT;

  IF v_ids <> '' AND v_ids NOT REGEXP '^[0-9]+(,[0-9]+)*$' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неверный список Id статусов';
  END IF;

  -- статусы без дочерних
  IF v_ids <> '' THEN
    SELECT IFNULL(GROUP_CONCAT(j.id), '') INTO v_free
      FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
     WHERE NOT EXISTS (SELECT 1 FROM hubtrade.documentstatuses c WHERE c.Parent_Status_Id = j.id);
    SET v_ids = v_free;
  END IF;

  IF v_ids <> '' THEN
    DELETE FROM hubtrade.whdocument_status_marks
     WHERE status_date IS NULL
       AND DocumentStatus_Id IN (
             SELECT j.id
               FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j);

    DELETE FROM hubtrade.contract_status_marks
     WHERE status_date IS NULL
       AND DocumentStatus_Id IN (
             SELECT j.id
               FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j);

    DELETE IGNORE FROM hubtrade.documentstatuses
     WHERE DocumentStatus_Id IN (
             SELECT j.id
               FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j);
  END IF;

  SELECT s.DocumentStatus_Id
    FROM JSON_TABLE(CONCAT('[', REPLACE(IFNULL(p_ids, ''), ' ', ''), ']'), '$[*]' COLUMNS (id INT PATH '$')) j
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = j.id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`DocStatus_GetByType`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocStatus_GetByType`(IN p_type_id INT)
begin
-- ---------------------------------------------------------------------
-- Статусы типа документа в порядке сортировки.
-- IsBase = 1 — базовый статус (есть код, его обрабатывает программа).
-- Используется: DocumentStatusRepository.GetByTypeAsync
-- ---------------------------------------------------------------------
  SELECT s.*, (s.DocumentStatus_Code IS NOT NULL) AS IsBase
    FROM hubtrade.documentstatuses s
   WHERE s.DocumentType_id = p_type_id
   ORDER BY s.DocumentStatus_Order;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`DocStatus_GetTransitions`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocStatus_GetTransitions`(IN p_type_id INT)
begin
-- ---------------------------------------------------------------------
-- Переходы между статусами типа документа: из какого статуса в какой.
-- Начальный статус документа — DRAFT; статус без переходов — финальный.
-- Используется: DocumentStatusRepository.GetTransitionsAsync
-- ---------------------------------------------------------------------
  SELECT tr.Transition_Id, tr.FromStatus_Id, tr.ToStatus_Id
    FROM hubtrade.documentstatus_transitions tr
    JOIN hubtrade.documentstatuses f ON f.DocumentStatus_Id = tr.FromStatus_Id
   WHERE f.DocumentType_id = p_type_id
   ORDER BY tr.FromStatus_Id, tr.ToStatus_Id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`DocStatus_SetTransitions`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocStatus_SetTransitions`(
  IN p_from_id  INT,
  IN p_to_ids   LONGTEXT)     -- JSON-массив id статусов, например [12,14]; не тип JSON: MySql.Data не распознаёт JSON в параметрах процедур
begin
-- =====================================================================
-- Заменяет все переходы из статуса p_from_id одной транзакцией.
--   * Пустой массив (или NULL) — переходов нет: статус становится финальным.
--   * Переход возможен только в другой статус того же типа документа.
-- Результат: переходы из p_from_id (Transition_Id, FromStatus_Id, ToStatus_Id).
-- Используется: DocumentStatusRepository.SetTransitionsAsync
-- =====================================================================
  DECLARE v_type_id INT;
  DECLARE v_ids     LONGTEXT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  SET v_ids = COALESCE(NULLIF(TRIM(p_to_ids), ''), '[]');
  IF JSON_VALID(v_ids) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Список статусов перехода задан неверно';
  END IF;
  IF JSON_TYPE(v_ids) <> 'ARRAY' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Список статусов перехода задан неверно';
  END IF;

  START TRANSACTION;
  -- блокируем статус: два одновременных изменения его переходов не смешаются
  SELECT DocumentType_id INTO v_type_id
    FROM hubtrade.documentstatuses WHERE DocumentStatus_Id = p_from_id FOR UPDATE;
  IF v_type_id IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Статус документа не найден';
  END IF;

  IF EXISTS (SELECT 1
               FROM JSON_TABLE(v_ids, '$[*]' COLUMNS (id INT PATH '$')) j
               LEFT JOIN hubtrade.documentstatuses s
                      ON s.DocumentStatus_Id = j.id AND s.DocumentType_id = v_type_id
              WHERE s.DocumentStatus_Id IS NULL OR j.id = p_from_id) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Переход возможен только в другой статус того же типа документа';
  END IF;

  DELETE FROM hubtrade.documentstatus_transitions WHERE FromStatus_Id = p_from_id;

  INSERT INTO hubtrade.documentstatus_transitions (FromStatus_Id, ToStatus_Id)
  SELECT DISTINCT p_from_id, j.id
    FROM JSON_TABLE(v_ids, '$[*]' COLUMNS (id INT PATH '$')) j;
  COMMIT;

  SELECT Transition_Id, FromStatus_Id, ToStatus_Id
    FROM hubtrade.documentstatus_transitions
   WHERE FromStatus_Id = p_from_id
   ORDER BY ToStatus_Id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`DocStatus_Update`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocStatus_Update`(
  IN p_id     INT,
  IN p_name   VARCHAR(100),
  IN p_short  VARCHAR(20))
begin
-- ---------------------------------------------------------------------
-- Изменение наименования и краткого наименования статуса одного типа.
-- Тот же код у других типов может называться по-своему: их не трогаем.
-- Код, тип и порядок не меняются.
-- Результат: одна строка — статус (s.*, IsBase).
-- Используется: DocumentStatusRepository.UpdateAsync
-- ---------------------------------------------------------------------
  IF COALESCE(TRIM(p_name), '') = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Укажите наименование статуса';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM hubtrade.documentstatuses WHERE DocumentStatus_Id = p_id) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Статус документа не найден';
  END IF;

  UPDATE hubtrade.documentstatuses
     SET DocumentStatus_Name  = TRIM(p_name),
         DocumentStatus_Short = NULLIF(TRIM(p_short), '')
   WHERE DocumentStatus_Id = p_id;

  SELECT s.*, (s.DocumentStatus_Code IS NOT NULL) AS IsBase
    FROM hubtrade.documentstatuses s
   WHERE s.DocumentStatus_Id = p_id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`DocStatus__CopyFromParent`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocStatus__CopyFromParent`(
  IN p_type_id INT)
begin
-- ---------------------------------------------------------------------
-- Копирование статусов и переходов родителя в новый тип (внутренняя).
-- Вызывается только при создании типа (DocType_Create), внутри его
-- транзакции: у нового типа статусов ещё нет. Дальше копии независимы:
-- изменения у родителя на потомка не влияют.
-- Переходы и родители статусов (Parent_Status_Id) сопоставляются по
-- порядку статуса (он уникален в типе).
-- Тип в корне (без родителя) — ничего не делает.
-- ---------------------------------------------------------------------
  INSERT INTO hubtrade.documentstatuses
    (DocumentType_id, DocumentStatus_Code, DocumentStatus_Name, DocumentStatus_Short, DocumentStatus_Order)
  SELECT n.DocumentType_Id, ps.DocumentStatus_Code, ps.DocumentStatus_Name,
         ps.DocumentStatus_Short, ps.DocumentStatus_Order
    FROM hubtrade.documenttypes n
    JOIN hubtrade.documentstatuses ps ON ps.DocumentType_id = n.ParentId
   WHERE n.DocumentType_Id = p_type_id;

  UPDATE hubtrade.documentstatuses ns
    JOIN hubtrade.documenttypes n     ON n.DocumentType_Id = ns.DocumentType_id
    JOIN hubtrade.documentstatuses ps ON ps.DocumentType_id = n.ParentId
                                   AND ps.DocumentStatus_Order = ns.DocumentStatus_Order
    JOIN hubtrade.documentstatuses pp ON pp.DocumentStatus_Id = ps.Parent_Status_Id
    JOIN hubtrade.documentstatuses np ON np.DocumentType_id = n.DocumentType_Id
                                   AND np.DocumentStatus_Order = pp.DocumentStatus_Order
     SET ns.Parent_Status_Id = np.DocumentStatus_Id
   WHERE ns.DocumentType_id = p_type_id;

  INSERT INTO hubtrade.documentstatus_transitions (FromStatus_Id, ToStatus_Id)
  SELECT nf.DocumentStatus_Id, nt.DocumentStatus_Id
    FROM hubtrade.documenttypes n
    JOIN hubtrade.documentstatuses pf ON pf.DocumentType_id = n.ParentId
    JOIN hubtrade.documentstatus_transitions tr ON tr.FromStatus_Id = pf.DocumentStatus_Id
    JOIN hubtrade.documentstatuses pt ON pt.DocumentStatus_Id = tr.ToStatus_Id
    JOIN hubtrade.documentstatuses nf ON nf.DocumentType_id = n.DocumentType_Id
                                   AND nf.DocumentStatus_Order = pf.DocumentStatus_Order
    JOIN hubtrade.documentstatuses nt ON nt.DocumentType_id = n.DocumentType_Id
                                   AND nt.DocumentStatus_Order = pt.DocumentStatus_Order
   WHERE n.DocumentType_Id = p_type_id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`DocType_Create`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocType_Create`(
  IN  p_parent_id               INT,
  IN  p_name                    VARCHAR(500),
  IN  p_code                    VARCHAR(100),
  IN  p_form                    VARCHAR(255),
  IN  p_kind_id                 INT,
  IN  p_contract_currency_type  TINYINT,
  IN  p_country_currency_id     INT,
  IN  p_data                    LONGTEXT,     -- JSON-текст; не тип JSON: MySql.Data не распознаёт JSON в параметрах процедур
  IN  p_view_master             VARCHAR(256),
  IN  p_view_detail             VARCHAR(256),
  IN  p_is_default              TINYINT,
  IN  p_is_contract             TINYINT,
  IN  p_approved_user_id        INT,
  IN  p_approved_by             VARCHAR(5),
  IN  p_approved_date           DATETIME,
  OUT p_id                      INT)
begin
-- =====================================================================
-- Создание типа документа со всеми атрибутами, одной транзакцией.
-- Тип можно создать под любым узлом (или в корне), код задаёт пользователь.
-- Код обязателен и уникален (ключ uq_documenttypes_code).
-- Ссылочные параметры со значением 0 и пустые строки записываются как NULL.
-- Новый тип получает копию статусов и переходов родителя (DocStatus__CopyFromParent).
-- Результат: OUT p_id и одна строка — созданный тип (t.*, ParentName).
-- Зависит от: DocType__RebuildSubtree, DocStatus__CopyFromParent
-- Используется: DocumentTypeRepository.CreateDocumentTypeAsync
-- =====================================================================
  DECLARE v_dummy INT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  IF COALESCE(TRIM(p_name), '') = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Укажите наименование типа документа';
  END IF;
  IF COALESCE(TRIM(p_code), '') = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Укажите код типа документа';
  END IF;
  IF EXISTS (SELECT 1 FROM hubtrade.documenttypes WHERE DocumentType_Code = TRIM(p_code)) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Тип документа с таким кодом уже есть';
  END IF;

  START TRANSACTION;
  IF NULLIF(p_parent_id, 0) IS NOT NULL THEN
    -- блокируем родителя: его путь не изменится, пока создаём потомка
    SET v_dummy = (SELECT DocumentType_Id FROM hubtrade.documenttypes
                    WHERE DocumentType_Id = p_parent_id FOR UPDATE);
    IF v_dummy IS NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Родительский тип не найден';
    END IF;
  END IF;

  INSERT INTO hubtrade.documenttypes
    (ParentId, DocumentType_Name, DocumentType_Code,
     DocumentType_Form, KindId, ContractCurrencyType_Id, rfr_countryCurr_Id,
     DocumentType_Data, ViewMaster, ViewDetail,
     DocumentType_IsDefault, IsContract,
     Approved_UserId, Approved_By, Approved_Date)
  VALUES
    (NULLIF(p_parent_id, 0), TRIM(p_name), TRIM(p_code),
     NULLIF(TRIM(p_form), ''), NULLIF(p_kind_id, 0),
     NULLIF(p_contract_currency_type, 0), NULLIF(p_country_currency_id, 0),
     p_data, NULLIF(TRIM(p_view_master), ''), NULLIF(TRIM(p_view_detail), ''),
     COALESCE(p_is_default, 0), COALESCE(p_is_contract, 0),
     NULLIF(p_approved_user_id, 0), NULLIF(TRIM(p_approved_by), ''), p_approved_date);
  SET p_id = LAST_INSERT_ID();

  CALL hubtrade.DocType__RebuildSubtree(p_id);
  CALL hubtrade.DocStatus__CopyFromParent(p_id);
  COMMIT;

  SELECT t.*, p.DocumentType_Name AS ParentName
    FROM hubtrade.documenttypes t
    LEFT JOIN hubtrade.documenttypes p ON p.DocumentType_Id = t.ParentId
   WHERE t.DocumentType_Id = p_id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`DocType_Delete`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocType_Delete`(IN p_ids TEXT)
begin
-- ---------------------------------------------------------------------
-- Удаление типов документов по списку Id одним запросом.
--   p_ids — Id через запятую: '120,121'.
--   * Удаляется только лист: тип с подчинёнными типами пропускает
--     DELETE IGNORE (внешний ключ fk_contracttypes_parent).
--     Подчинённые удаляются раньше родителя (по глубине в дереве),
--     поэтому родитель и его потомки из одного списка удаляются за раз.
--   * Статусы типа удаляются вместе с ним (CASCADE). Тип, на который
--     или на чьи статусы ссылаются документы, не удаляется (внешние ключи).
--   * Id, которых нет в базе, считаются удалёнными.
-- Результат: DocumentType_Id неудалённых типов.
-- Используется: DocumentTypeRepository.DeleteIdsAsync, DeleteByIdAsync
-- ---------------------------------------------------------------------
  DECLARE v_ids TEXT DEFAULT REPLACE(IFNULL(p_ids, ''), ' ', '');

  IF v_ids <> '' AND v_ids NOT REGEXP '^[0-9]+(,[0-9]+)*$' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неверный список Id типов документов';
  END IF;

  IF v_ids <> '' THEN
    -- глубина каждого типа из списка: число его предков
    DROP TEMPORARY TABLE IF EXISTS tmp_doctype_del;
    CREATE TEMPORARY TABLE tmp_doctype_del (id INT PRIMARY KEY, lvl INT NOT NULL);
    INSERT INTO tmp_doctype_del (id, lvl)
    WITH RECURSIVE up AS (
      SELECT d.DocumentType_Id AS id, d.ParentId AS parent_id, 0 AS lvl
        FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
        JOIN hubtrade.documenttypes d ON d.DocumentType_Id = j.id
      UNION ALL
      SELECT up.id, d.ParentId, up.lvl + 1
        FROM up
        JOIN hubtrade.documenttypes d ON d.DocumentType_Id = up.parent_id
    )
    SELECT id, MAX(lvl) FROM up GROUP BY id;

    DELETE IGNORE FROM hubtrade.documenttypes
     WHERE DocumentType_Id IN (
             SELECT j.id
               FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j)
     ORDER BY (SELECT t.lvl FROM tmp_doctype_del t WHERE t.id = DocumentType_Id) DESC;

    DROP TEMPORARY TABLE IF EXISTS tmp_doctype_del;
  END IF;

  SELECT d.DocumentType_Id
    FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
    JOIN hubtrade.documenttypes d ON d.DocumentType_Id = j.id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`DocType_GetBranch`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocType_GetBranch`(IN Code VARCHAR(250))
BEGIN
-- ---------------------------------------------------------------------
-- Ветка типа документа по коду: все предки узла, сам узел и все потомки.
--   * Code пустой или NULL — весь справочник.
--   * Код не найден — пустой результат.
--   * Код не уникален — берётся узел с меньшим Id.
--   * Ветка строится по ParentId рекурсивно, не зависит от ids / Parents.
-- Результат: t.*, ParentName; сортировка по Parents.
-- Используется: DocumentTypeRepository.GetBranchAsync
-- ---------------------------------------------------------------------
  DECLARE v_id INT;

  IF COALESCE(TRIM(Code), '') = '' THEN
    SELECT t.*, p.DocumentType_Name AS ParentName
      FROM hubtrade.documenttypes t
      LEFT JOIN hubtrade.documenttypes p ON p.DocumentType_Id = t.ParentId
     ORDER BY t.Parents;
  ELSE
    SET v_id = (SELECT DocumentType_Id
                  FROM hubtrade.documenttypes
                 WHERE DocumentType_Code = TRIM(Code)
                 ORDER BY DocumentType_Id
                 LIMIT 1);

    -- v_id = NULL (код не найден) — обе рекурсии пустые, результат пустой
    WITH RECURSIVE
      up AS (                                   -- сам узел и все предки
        SELECT DocumentType_Id AS id, ParentId AS parent_id
          FROM hubtrade.documenttypes WHERE DocumentType_Id = v_id
        UNION ALL
        SELECT d.DocumentType_Id, d.ParentId
          FROM hubtrade.documenttypes d JOIN up ON d.DocumentType_Id = up.parent_id
      ),
      down AS (                                 -- сам узел и все потомки
        SELECT DocumentType_Id AS id
          FROM hubtrade.documenttypes WHERE DocumentType_Id = v_id
        UNION ALL
        SELECT d.DocumentType_Id
          FROM hubtrade.documenttypes d JOIN down ON d.ParentId = down.id
      ),
      branch AS (
        SELECT id FROM up
        UNION
        SELECT id FROM down
      )
    SELECT t.*, p.DocumentType_Name AS ParentName
      FROM branch b
      JOIN hubtrade.documenttypes t ON t.DocumentType_Id = b.id
      LEFT JOIN hubtrade.documenttypes p ON p.DocumentType_Id = t.ParentId
     ORDER BY t.Parents;
  END IF;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`DocType_GetChilds`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocType_GetChilds`(IN Code VARCHAR(250))
begin
-- ---------------------------------------------------------------------
-- Тип документа по коду и все его потомки (без предков).
--   * Код не найден — пустой результат.
--   * Код не уникален — берётся узел с меньшим Id.
-- Результат: t.*, ParentName; сортировка по Parents.
-- Используется: DocumentTypeRepository.GetChildsAsync
-- ---------------------------------------------------------------------
  DECLARE v_id INT;

  SET v_id = (SELECT DocumentType_Id
                FROM hubtrade.documenttypes
               WHERE DocumentType_Code = TRIM(Code)
               ORDER BY DocumentType_Id
               LIMIT 1);

  SELECT t.*, p.DocumentType_Name AS ParentName
    FROM hubtrade.documenttypes t
    LEFT JOIN hubtrade.documenttypes p ON p.DocumentType_Id = t.ParentId
   WHERE FIND_IN_SET(v_id, t.ids)
   ORDER BY t.Parents;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`DocType_Move`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocType_Move`(IN p_id INT, IN p_new_parent_id INT)
begin
-- ---------------------------------------------------------------------
-- Перенос узла (со всем поддеревом) к другому родителю.
-- p_new_parent_id = NULL — в корень.
-- Статусы и переходы узла и поддерева не меняются.
-- Зависит от: DocType__RebuildSubtree
-- Используется: DocumentTypeRepository.MoveDocumentTypeAsync
-- ---------------------------------------------------------------------
  DECLARE v_dummy INT;
  DECLARE v_cycle INT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  START TRANSACTION;
  SET v_dummy = (SELECT DocumentType_Id FROM hubtrade.documenttypes
                  WHERE DocumentType_Id = p_id FOR UPDATE);
  IF v_dummy IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Тип документа не найден';
  END IF;

  IF p_new_parent_id IS NOT NULL THEN
    SET v_dummy = (SELECT DocumentType_Id FROM hubtrade.documenttypes
                    WHERE DocumentType_Id = p_new_parent_id FOR UPDATE);
    IF v_dummy IS NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Новый родительский тип не найден';
    END IF;

    -- новый родитель не может лежать внутри переносимого поддерева
    WITH RECURSIVE sub AS (
      SELECT DocumentType_Id AS id FROM hubtrade.documenttypes WHERE DocumentType_Id = p_id
      UNION ALL
      SELECT c.DocumentType_Id FROM hubtrade.documenttypes c JOIN sub ON c.ParentId = sub.id
    )
    SELECT COUNT(*) INTO v_cycle FROM sub WHERE id = p_new_parent_id;
    IF v_cycle > 0 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Нельзя перенести тип внутрь его собственного поддерева';
    END IF;
  END IF;

  UPDATE hubtrade.documenttypes SET ParentId = p_new_parent_id WHERE DocumentType_Id = p_id;
  CALL hubtrade.DocType__RebuildSubtree(p_id);
  COMMIT;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`DocType_RebuildPaths`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocType_RebuildPaths`()
begin
-- ---------------------------------------------------------------------
-- Полный пересчёт ids/Parents по всему справочнику (ремонт после
-- ручных правок). Безопасно запускать в любой момент.
-- Приложением не вызывается — служебная.
-- ---------------------------------------------------------------------
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  START TRANSACTION;
  UPDATE hubtrade.documenttypes d
  JOIN (
    WITH RECURSIVE t AS (
      SELECT DocumentType_Id AS id,
             CAST(DocumentType_Id AS CHAR(1000)) AS path,
             CAST(DocumentType_Name AS CHAR(10000)) AS names
        FROM hubtrade.documenttypes WHERE ParentId IS NULL
      UNION ALL
      SELECT c.DocumentType_Id, CONCAT(t.path, ',', c.DocumentType_Id),
             CONCAT(t.names, ' \\ ', c.DocumentType_Name)
        FROM hubtrade.documenttypes c JOIN t ON c.ParentId = t.id
    )
    SELECT id, path, names FROM t
  ) x ON x.id = d.DocumentType_Id
  SET d.ids = x.path,
      d.Parents = x.names;
  COMMIT;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`DocType_Update`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocType_Update`(
  IN p_id                      INT,
  IN p_name                    VARCHAR(500),
  IN p_code                    VARCHAR(100),
  IN p_form                    VARCHAR(255),
  IN p_kind_id                 INT,
  IN p_contract_currency_type  TINYINT,
  IN p_country_currency_id     INT,
  IN p_data                    LONGTEXT,      -- JSON-текст; не тип JSON: MySql.Data не распознаёт JSON в параметрах процедур
  IN p_view_master             VARCHAR(256),
  IN p_view_detail             VARCHAR(256),
  IN p_is_default              TINYINT,
  IN p_is_contract             TINYINT,
  IN p_approved_user_id        INT,
  IN p_approved_by             VARCHAR(5),
  IN p_approved_date           DATETIME)
BEGIN
-- =====================================================================
-- Изменение атрибутов типа документа одной транзакцией.
-- НЕ меняет ParentId (перенос — DocType_Move).
-- Код обязателен и уникален (ключ uq_documenttypes_code).
-- При смене названия пересчитывает Parents у всего поддерева.
-- Ссылочные параметры со значением 0 и пустые строки записываются как NULL.
-- Результат: одна строка — тип (t.*, ParentName).
-- Зависит от: DocType__RebuildSubtree
-- Используется: DocumentTypeRepository.UpdateDocumentTypeAsync
-- =====================================================================
  DECLARE v_old_name VARCHAR(500);
  DECLARE v_found    INT DEFAULT 0;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  IF COALESCE(TRIM(p_name), '') = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Укажите наименование типа документа';
  END IF;
  IF COALESCE(TRIM(p_code), '') = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Укажите код типа документа';
  END IF;
  IF EXISTS (SELECT 1 FROM hubtrade.documenttypes
              WHERE DocumentType_Code = TRIM(p_code) AND DocumentType_Id <> p_id) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Тип документа с таким кодом уже есть';
  END IF;

  START TRANSACTION;
  SELECT COUNT(*), MAX(DocumentType_Name) INTO v_found, v_old_name
    FROM hubtrade.documenttypes WHERE DocumentType_Id = p_id FOR UPDATE;
  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Тип документа не найден';
  END IF;

  UPDATE hubtrade.documenttypes
     SET DocumentType_Name       = TRIM(p_name),
         DocumentType_Code       = TRIM(p_code),
         DocumentType_Form       = NULLIF(TRIM(p_form), ''),
         KindId                  = NULLIF(p_kind_id, 0),
         ContractCurrencyType_Id = NULLIF(p_contract_currency_type, 0),
         rfr_countryCurr_Id      = NULLIF(p_country_currency_id, 0),
         DocumentType_Data       = p_data,
         ViewMaster              = NULLIF(TRIM(p_view_master), ''),
         ViewDetail              = NULLIF(TRIM(p_view_detail), ''),
         DocumentType_IsDefault  = COALESCE(p_is_default, 0),
         IsContract              = COALESCE(p_is_contract, 0),
         Approved_UserId         = NULLIF(p_approved_user_id, 0),
         Approved_By             = NULLIF(TRIM(p_approved_by), ''),
         Approved_Date           = p_approved_date
   WHERE DocumentType_Id = p_id;

  -- новое название — пересчитать Parents у узла и всех потомков
  IF NOT (TRIM(p_name) <=> v_old_name) THEN
    CALL hubtrade.DocType__RebuildSubtree(p_id);
  END IF;
  COMMIT;

  SELECT t.*, p.DocumentType_Name AS ParentName
    FROM hubtrade.documenttypes t
    LEFT JOIN hubtrade.documenttypes p ON p.DocumentType_Id = t.ParentId
   WHERE t.DocumentType_Id = p_id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`DocType__RebuildSubtree`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocType__RebuildSubtree`(IN p_id INT)
begin
-- ---------------------------------------------------------------------
-- Пересчёт ids/Parents у узла и всех его потомков (внутренняя).
-- Путь узла строится от его текущего родителя.
-- Транзакцией не управляет: вызывается из DocType_Create,
-- DocType_Update, DocType_Move, DocType_Rename.
-- ---------------------------------------------------------------------
  UPDATE hubtrade.documenttypes d
  JOIN (
    WITH RECURSIVE t AS (
      SELECT n.DocumentType_Id AS id,
             CAST(IF(p.DocumentType_Id IS NULL, n.DocumentType_Id,
                     CONCAT(p.ids, ',', n.DocumentType_Id)) AS CHAR(1000)) AS path,
             CAST(IF(p.DocumentType_Id IS NULL, n.DocumentType_Name,
                     CONCAT(p.Parents, ' \\ ', n.DocumentType_Name)) AS CHAR(10000)) AS names
        FROM hubtrade.documenttypes n
        LEFT JOIN hubtrade.documenttypes p ON p.DocumentType_Id = n.ParentId
       WHERE n.DocumentType_Id = p_id
      UNION ALL
      SELECT c.DocumentType_Id,
             CONCAT(t.path, ',', c.DocumentType_Id),
             CONCAT(t.names, ' \\ ', c.DocumentType_Name)
        FROM hubtrade.documenttypes c
        JOIN t ON c.ParentId = t.id
    )
    SELECT id, path, names FROM t
  ) x ON x.id = d.DocumentType_Id
  SET d.ids = x.path,
      d.Parents = x.names;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`EditRole`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`EditRole`(IN _Id int, IN _Name varchar(100), IN _IsDefault tinyint(1), IN _IsChecked tinyint(1), IN _IsApproved tinyint(1), IN _UserId int)
BEGIN
  UPDATE roles
  SET Role_Name = _Name,
      Role_Default = _IsDefault
  WHERE Role_Id = _Id;

  SELECT
    r.Role_Checked,
    r.Role_Approved,
    mu.UserAbbrev INTO @Checked, @Approved, @Abbrev
  FROM roles r
    LEFT JOIN refers.m_user mu
      ON mu.UserId = _UserId
  WHERE r.Role_Id = _Id;

  IF @Checked != _IsChecked THEN
    UPDATE roles
    SET Role_Checked = _IsChecked,
        Role_CheckedBy = @Abbrev
      WHERE Role_Id = _Id;
  END IF;

  IF @Approved != _IsApproved THEN
    UPDATE roles
    SET Role_Approved = _IsApproved,
        Role_ApprovedBy = @Abbrev
      WHERE Role_Id = _Id;
  END IF;
  
  select * from roles WHERE Role_Id = _Id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`GetSubjectRightsOverview`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`GetSubjectRightsOverview`(IN _SubjectId int)
BEGIN

    SELECT ro.Right_Object_Id,
           ro.Right_Object_ParentId,
           ro.Right_Object_IsGroup,
           ro.Right_Object_Code,
           ro.Right_Object_PathCode,
           ro.Right_Object_Name,
           ro.Right_Object_CheckAndApproveEnable,
           MAX(IFNULL(rr.Role_Right_CheckValue, 0))   AS CheckValue,
           MAX(IFNULL(rr.Role_Right_ApproveValue, 0)) AS ApproveValue,
           IFNULL(
                   (SELECT Right_Values_ValueDisplayName
                    FROM right_values
                    WHERE Right_Values_Value = MAX(rr.Right_Values_Value)),
                   (SELECT Right_Values_ValueDisplayName
                    FROM right_values
                    WHERE Right_Values_Value = 0)
           )                                          AS Value
    FROM right_objects ro
             LEFT JOIN role_rights rr
                       ON rr.Right_Object_Id = ro.Right_Object_Id
                           AND rr.Role_Id IN (SELECT Role_Id
                                              FROM subject_roles
                                              WHERE Right_Subject_Id = _SubjectId)
    GROUP BY ro.Right_Object_Code
    ORDER BY ro.Right_Object_PathCode ASC;

END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`WhDocLine_Create`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDocLine_Create`(
  IN  p_document_id INT,
  IN  p_order       INT,
  IN  p_good_id     INT,
  IN  p_name        VARCHAR(255),
  IN  p_unit_id     INT,
  IN  p_qty         DECIMAL(20,2),
  IN  p_price       DECIMAL(20,2),
  IN  p_amount      DECIMAL(20,2),
  IN  p_vat_prc     DECIMAL(5,2),
  IN  p_sum_vat     DECIMAL(20,2),
  IN  p_sum         DECIMAL(20,2),
  IN  p_comment     TEXT,
  IN  p_place_from_id INT,      -- место отбора (место хранения склада-отправителя); NULL/0 — без места
  IN  p_place_to_id   INT,      -- место приёмки (место хранения склада-получателя); NULL/0 — без места
  IN  p_user_id     INT,
  IN  p_user_by     VARCHAR(50),
  OUT p_id          INT)
begin
-- ---------------------------------------------------------------------
-- Добавление одной строки складского документа.
--   * Добавлять можно только в документ в статусе DRAFT.
--   * p_order — номер строки, уникален в документе. 0 или NULL —
--     следующий после последнего.
--   * Единица измерения берётся ТОЛЬКО из товара (rfr_goods_tree.UnitId);
--     p_unit_id оставлен для совместимости и не используется.
--   * Суммы приходят готовыми из клиента и не пересчитываются.
--   * Места хранения (необязательны): место отбора — склада-отправителя,
--     место приёмки — склада-получателя (WhDoc__CheckLinePlaces).
--   * Своей транзакции нет: вызывается в транзакции репозитория.
-- Результат: p_id — Id новой строки.
-- Используется: WhDocumentRepository.CreateAsync, AddLinesAsync
-- ---------------------------------------------------------------------
  DECLARE v_code  VARCHAR(30);
  DECLARE v_found INT DEFAULT 0;
  DECLARE v_order INT DEFAULT NULLIF(p_order, 0);
  DECLARE v_good  INT DEFAULT 0;
  DECLARE v_unit  INT DEFAULT NULL;

  SELECT 1, d.Status_Code INTO v_found, v_code
    FROM hubtrade.wh_documents d
   WHERE d.WhDocument_Id = p_document_id;

  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;
  IF NOT (v_code <=> 'DRAFT') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Изменять строки можно только у документа в статусе DRAFT';
  END IF;
  IF NULLIF(p_good_id, 0) IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'В строке документа не указан товар';
  END IF;

  SELECT 1, NULLIF(g.UnitId, 0) INTO v_good, v_unit
    FROM global_db.rfr_goods_tree g
   WHERE g.MGoodGroupId = p_good_id;

  IF v_good = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Товар строки не найден в справочнике товаров';
  END IF;
  IF v_unit IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'У товара не указана единица измерения';
  END IF;

  CALL hubtrade.WhDoc__CheckLinePlaces(p_document_id, NULLIF(p_place_from_id, 0), NULLIF(p_place_to_id, 0));

  IF v_order IS NULL THEN
    SELECT IFNULL(MAX(l.WhDocLine_Order), 0) + 1 INTO v_order
      FROM hubtrade.wh_document_lines l
     WHERE l.WhDocument_Id = p_document_id;
  ELSEIF EXISTS (SELECT 1 FROM hubtrade.wh_document_lines l
                  WHERE l.WhDocument_Id = p_document_id AND l.WhDocLine_Order = v_order) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Строка с таким номером уже есть в документе';
  END IF;

  INSERT INTO hubtrade.wh_document_lines
         (WhDocument_Id, WhDocLine_Order, MGoodGroupId, WhDocLine_Name, UnitId,
          WhDocLine_Qty, WhDocLine_Price, WhDocLine_Amount, WhDocLine_VatPrc,
          WhDocLine_SumVat, WhDocLine_Sum, WhDocLine_Comment, PlaceFrom_Id, PlaceTo_Id,
          create_at, create_by, create_userid)
  VALUES (p_document_id, v_order, p_good_id, NULLIF(p_name, ''), v_unit,
          IFNULL(p_qty, 0), p_price, p_amount, p_vat_prc,
          p_sum_vat, p_sum, NULLIF(p_comment, ''), NULLIF(p_place_from_id, 0), NULLIF(p_place_to_id, 0),
          NOW(), p_user_by, NULLIF(p_user_id, 0));

  SET p_id = LAST_INSERT_ID();
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`WhDocLine_Delete`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDocLine_Delete`(
  IN p_ids TEXT)
begin
-- ---------------------------------------------------------------------
-- Удаление строк складских документов по списку Id одним запросом.
--   p_ids — Id через запятую: '101,102'.
--   * Удаляются только строки документов в статусе DRAFT (условие в WHERE).
--   * Своей транзакции нет: вызывается внутри транзакции репозитория.
--   * Id, которых нет в базе, считаются удалёнными.
-- Результат: WhDocLine_Id неудалённых строк.
-- Используется: WhDocumentRepository.DeleteLinesAsync
-- ---------------------------------------------------------------------
  DECLARE v_ids TEXT DEFAULT REPLACE(IFNULL(p_ids, ''), ' ', '');

  IF v_ids <> '' AND v_ids NOT REGEXP '^[0-9]+(,[0-9]+)*$' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неверный список Id строк документа';
  END IF;

  IF v_ids <> '' THEN
    DELETE IGNORE FROM hubtrade.wh_document_lines
     WHERE WhDocLine_Id IN (
             SELECT j.id
               FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j)
       AND WhDocument_Id IN (
             SELECT d.WhDocument_Id
               FROM hubtrade.wh_documents d
              WHERE d.Status_Code = 'DRAFT');
  END IF;

  SELECT l.WhDocLine_Id
    FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
    JOIN hubtrade.wh_document_lines l ON l.WhDocLine_Id = j.id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`WhDocLine_Update`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDocLine_Update`(
  IN p_id      INT,
  IN p_mask    TEXT,
  IN p_order   INT,
  IN p_name    VARCHAR(255),
  IN p_qty     DECIMAL(20,2),
  IN p_price   DECIMAL(20,2),
  IN p_amount  DECIMAL(20,2),
  IN p_vat_prc DECIMAL(5,2),
  IN p_sum_vat DECIMAL(20,2),
  IN p_sum     DECIMAL(20,2),
  IN p_comment TEXT,
  IN p_place_from_id INT,      -- место отбора; NULL/0 — без места
  IN p_place_to_id   INT,      -- место приёмки; NULL/0 — без места
  IN p_user_id INT,
  IN p_user_by VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Изменение одной строки складского документа.
--   p_mask — изменяемые поля через запятую, имена как в proto WhDocumentLine:
--     order, name, quantity, price, amount, vat_prc, sum_vat, sum, comment,
--     place_from, place_to.
--   * Товар и единица измерения не меняются (единица — только из товара).
--   * Изменять можно только строки документа в статусе DRAFT. Места
--     хранения (place_from, place_to — одни, без других полей) можно менять
--     и в CONFIRMED / INPROCESS: их указывает кладовщик в ордере.
--   * Место отбора — место хранения склада-отправителя, место приёмки —
--     склада-получателя (WhDoc__CheckLinePlaces).
--   * order — номер строки, уникален в документе.
--   * Суммы приходят готовыми из клиента и не пересчитываются.
--   * Своей транзакции нет: вызывается в транзакции репозитория.
-- Используется: WhDocumentRepository.UpdateLineAsync
-- ---------------------------------------------------------------------
  DECLARE v_mask  TEXT DEFAULT REPLACE(IFNULL(p_mask, ''), ' ', '');
  DECLARE v_found INT DEFAULT 0;
  DECLARE v_doc   INT;
  DECLARE v_code  VARCHAR(30);
  DECLARE v_place_only TINYINT DEFAULT 0;

  SELECT 1, l.WhDocument_Id, d.Status_Code INTO v_found, v_doc, v_code
    FROM hubtrade.wh_document_lines l
    JOIN hubtrade.wh_documents d ON d.WhDocument_Id = l.WhDocument_Id
   WHERE l.WhDocLine_Id = p_id
     FOR UPDATE;

  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Строка документа не найдена';
  END IF;
  SET v_place_only = v_mask <> ''
                     AND REPLACE(REPLACE(REPLACE(v_mask, 'place_from', ''), 'place_to', ''), ',', '') = '';
  IF NOT (v_code <=> 'DRAFT' OR (v_place_only AND v_code IN ('CONFIRMED', 'INPROCESS'))) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Изменять строки можно только у документа в статусе DRAFT (места хранения — до исполнения)';
  END IF;
  CALL hubtrade.WhDoc__CheckLinePlaces(v_doc,
       IF(FIND_IN_SET('place_from', v_mask), NULLIF(p_place_from_id, 0), NULL),
       IF(FIND_IN_SET('place_to', v_mask),   NULLIF(p_place_to_id, 0),   NULL));
  IF FIND_IN_SET('order', v_mask) THEN
    IF NULLIF(p_order, 0) IS NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указан номер строки';
    END IF;
    IF EXISTS (SELECT 1 FROM hubtrade.wh_document_lines l
                WHERE l.WhDocument_Id = v_doc AND l.WhDocLine_Order = p_order AND l.WhDocLine_Id <> p_id) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Строка с таким номером уже есть в документе';
    END IF;
  END IF;

  UPDATE hubtrade.wh_document_lines l
     SET l.WhDocLine_Order   = IF(FIND_IN_SET('order', v_mask),    p_order,                 l.WhDocLine_Order),
         l.WhDocLine_Name    = IF(FIND_IN_SET('name', v_mask),     NULLIF(TRIM(p_name), ''), l.WhDocLine_Name),
         l.WhDocLine_Qty     = IF(FIND_IN_SET('quantity', v_mask), IFNULL(p_qty, 0),        l.WhDocLine_Qty),
         l.WhDocLine_Price   = IF(FIND_IN_SET('price', v_mask),    p_price,                 l.WhDocLine_Price),
         l.WhDocLine_Amount  = IF(FIND_IN_SET('amount', v_mask),   p_amount,                l.WhDocLine_Amount),
         l.WhDocLine_VatPrc  = IF(FIND_IN_SET('vat_prc', v_mask),  p_vat_prc,               l.WhDocLine_VatPrc),
         l.WhDocLine_SumVat  = IF(FIND_IN_SET('sum_vat', v_mask),  p_sum_vat,               l.WhDocLine_SumVat),
         l.WhDocLine_Sum     = IF(FIND_IN_SET('sum', v_mask),      p_sum,                   l.WhDocLine_Sum),
         l.WhDocLine_Comment = IF(FIND_IN_SET('comment', v_mask),  NULLIF(p_comment, ''),   l.WhDocLine_Comment),
         l.PlaceFrom_Id      = IF(FIND_IN_SET('place_from', v_mask), NULLIF(p_place_from_id, 0), l.PlaceFrom_Id),
         l.PlaceTo_Id        = IF(FIND_IN_SET('place_to', v_mask),   NULLIF(p_place_to_id, 0),   l.PlaceTo_Id),
         l.update_at     = NOW(),
         l.update_by     = p_user_by,
         l.update_userid = NULLIF(p_user_id, 0)
   WHERE l.WhDocLine_Id = p_id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`WhDoc_Create`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDoc_Create`(
  IN  p_type_id            INT,
  IN  p_number             VARCHAR(50),
  IN  p_date               DATE,
  IN  p_date_operation     DATETIME,
  IN  p_reserve_date_from  DATE,
  IN  p_reserve_date_to    DATE,
  IN  p_contragent_from_id INT,
  IN  p_contragent_to_id   INT,
  IN  p_via_contragent_id  INT,
  IN  p_location_from_id   INT,
  IN  p_location_to_id     INT,
  IN  p_is_own_transfer    TINYINT,
  IN  p_contract_id        INT,
  IN  p_request_id         INT,
  IN  p_basis_id           INT,
  IN  p_currency_id        INT,
  IN  p_comment            TEXT,
  IN  p_user_id            INT,
  IN  p_user_by            VARCHAR(50),
  OUT p_id                 INT)
begin
-- ---------------------------------------------------------------------
-- Создание заголовка складского документа в статусе DRAFT
-- (с первой строкой истории статусов).
--   * Тип должен иметь форму (DocumentType_Form) и не быть представлением
--     (Base_Type_Id): ордер-представление показывает документы базового типа.
--   * Если у типа заданы переходы, среди них должен быть переход пользователя
--     из DRAFT: иначе документы типа создаёт только система
--     (например, «Прием с другого склада»).
--   * Заявка (p_request_id) должна быть документом типа 'Request_%'.
--     Если контракт не указан, он берётся из заявки.
--   * Даты брони (p_reserve_date_from / p_reserve_date_to, у брони):
--     начало не позже окончания.
--   * 0 в ссылках считается NULL.
--   * Своей транзакции нет: строки пишет репозиторий в той же транзакции.
-- Результат: p_id — Id нового документа.
-- Используется: WhDocumentRepository.CreateAsync
-- ---------------------------------------------------------------------
  DECLARE v_request_id  INT DEFAULT NULLIF(p_request_id, 0);
  DECLARE v_contract_id INT DEFAULT NULLIF(p_contract_id, 0);

  IF p_date IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указана дата документа';
  END IF;

  IF p_reserve_date_from > p_reserve_date_to THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Дата начала брони позже даты окончания';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM hubtrade.documenttypes t
                  WHERE t.DocumentType_Id = p_type_id
                    AND IFNULL(TRIM(t.DocumentType_Form), '') <> '') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Для типа документа не указана форма: создать документ этого типа нельзя';
  END IF;

  IF EXISTS (SELECT 1 FROM hubtrade.documenttypes t
              WHERE t.DocumentType_Id = p_type_id AND t.Base_Type_Id IS NOT NULL) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ создаётся в заявке, а не в ордере';
  END IF;

  IF EXISTS (SELECT 1 FROM hubtrade.documenttype_transitions x WHERE x.DocumentType_Id = p_type_id)
     AND NOT EXISTS (SELECT 1 FROM hubtrade.documenttype_transitions x
                      WHERE x.DocumentType_Id = p_type_id AND x.From_Code = 'DRAFT' AND x.Is_System = 0) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документы этого типа создаёт система';
  END IF;

  CALL hubtrade.WhDoc__CheckRequest(v_request_id);

  IF v_contract_id IS NULL AND v_request_id IS NOT NULL THEN
    SELECT r.Contract_Id INTO v_contract_id
      FROM hubtrade.wh_documents r
     WHERE r.WhDocument_Id = v_request_id;
  END IF;

  INSERT INTO hubtrade.wh_documents
         (DocumentType_Id, Status_Code, Status_Date, WhDocument_Number, WhDocument_Date,
          WhDocument_DateOperation, Reserve_Date_From, Reserve_Date_To, ContragentFrom_Id, ContragentTo_Id, ViaContragent_Id,
          LocationFrom_Id, LocationTo_Id, IsOwnTransfer, Contract_Id, Request_Id,
          Basis_Id, CurrencyId, WhDocument_Comment,
          create_at, create_by, create_userid)
  VALUES (p_type_id, 'DRAFT', NOW(), NULLIF(TRIM(p_number), ''), p_date,
          p_date_operation, p_reserve_date_from, p_reserve_date_to, NULLIF(p_contragent_from_id, 0), NULLIF(p_contragent_to_id, 0), NULLIF(p_via_contragent_id, 0),
          NULLIF(p_location_from_id, 0), NULLIF(p_location_to_id, 0), IFNULL(p_is_own_transfer, 0),
          v_contract_id, v_request_id,
          NULLIF(p_basis_id, 0), NULLIF(p_currency_id, 0), NULLIF(p_comment, ''),
          NOW(), p_user_by, NULLIF(p_user_id, 0));

  SET p_id = LAST_INSERT_ID();

  INSERT INTO hubtrade.whdocument_status_history
         (WhDocument_Id, View_Type_Id, From_Code, To_Code, Status_Date, Is_System, create_at, create_by, create_userid)
  VALUES (p_id, p_type_id, NULL, 'DRAFT', NOW(), 0, NOW(), p_user_by, NULLIF(p_user_id, 0));
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`WhDoc_Delete`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDoc_Delete`(
  IN p_ids TEXT)
begin
-- ---------------------------------------------------------------------
-- Удаление складских документов по списку Id одним запросом.
--   p_ids — Id через запятую: '12,15,20'.
--   * ВРЕМЕННО (скрипт 38): документы удаляются в любом статусе.
--   * Вместе с документом удаляются документы, которые система создала по нему
--     (у типа нет ручного перехода из DRAFT; ссылка Basis_Id) — приём с другого склада.
--   * Документ, на который ссылается другой документ (заявка, основание),
--     не удаляется: его пропускает DELETE IGNORE (внешний ключ).
--     ORDER BY Id DESC: ссылающийся документ удаляется раньше основания.
--   * Строки и история статусов удаляются каскадом.
--   * Id, которых нет в базе, считаются удалёнными.
-- Результат: WhDocument_Id неудалённых документов.
-- Используется: WhDocumentRepository.DeleteIdsAsync
-- ---------------------------------------------------------------------
  DECLARE v_ids TEXT DEFAULT REPLACE(IFNULL(p_ids, ''), ' ', '');

  IF v_ids <> '' AND v_ids NOT REGEXP '^[0-9]+(,[0-9]+)*$' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неверный список Id документов';
  END IF;

  IF v_ids <> '' THEN
    -- Документы, созданные системой по удаляемым документам
    DELETE IGNORE c
      FROM hubtrade.wh_documents c
     WHERE c.Basis_Id IN (
             SELECT j.id
               FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j)
       AND NOT EXISTS (SELECT 1 FROM hubtrade.documenttype_transitions x
                        WHERE x.DocumentType_Id = c.DocumentType_Id
                          AND x.From_Code = 'DRAFT' AND x.Is_System = 0);

    DELETE IGNORE FROM hubtrade.wh_documents
     WHERE WhDocument_Id IN (
             SELECT j.id
               FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j)
     ORDER BY WhDocument_Id DESC;
  END IF;

  SELECT d.WhDocument_Id
    FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
    JOIN hubtrade.wh_documents d ON d.WhDocument_Id = j.id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`WhDoc_GetStatus`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDoc_GetStatus`(
  IN p_id      INT,
  IN p_view_id INT)
begin
-- ---------------------------------------------------------------------
-- Статус складского документа для формы статусов, в представлении
-- p_view_id (0/NULL — тип документа). Четыре результата:
--   1. Документ: текущий статус (код, наименование в представлении,
--      краткое, дата).
--   2. История: переходы по порядку (наименования — в представлении).
--   3. Переходы пользователя из текущего статуса в этом представлении
--      (системные не показываются).
--   4. Статусы представления для формы: те, что есть в его переходах
--      (ручных и системных) и в переходах его ордер-представлений (у заявки
--      видны «Исполнен» и «Отклонен», которые ставит кладовщик в ордере),
--      и текущий статус документа; по порядку.
--      Is_Final = 1 — окончательный статус: из него нет переходов ни в одном
--      представлении документа (тип документа и его ордера), ни ручных, ни системных.
-- Используется: WhDocumentRepository.GetStatusAsync
-- ---------------------------------------------------------------------
  DECLARE v_type_id INT;
  DECLARE v_view_id INT;
  DECLARE v_code    VARCHAR(30);

  SELECT d.DocumentType_Id, d.Status_Code INTO v_type_id, v_code
    FROM hubtrade.wh_documents d WHERE d.WhDocument_Id = p_id;
  IF v_type_id IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;
  SET v_view_id = IFNULL(NULLIF(p_view_id, 0), v_type_id);

  SELECT d.WhDocument_Id, v_view_id AS View_Type_Id, d.Status_Code, d.Status_Date,
         IFNULL(n.Status_Name, b.DocumentStatus_Name) AS Status_Name, b.DocumentStatus_Short AS Status_Short
    FROM hubtrade.wh_documents d
    JOIN hubtrade.documentstatus_base b ON b.DocumentStatus_Code = d.Status_Code
    LEFT JOIN hubtrade.documenttype_status_names n ON n.DocumentType_Id = v_view_id AND n.Status_Code = d.Status_Code
   WHERE d.WhDocument_Id = p_id;

  SELECT h.History_Id, h.From_Code, IFNULL(nf.Status_Name, bf.DocumentStatus_Name) AS From_Name,
         h.To_Code, IFNULL(nt.Status_Name, bt.DocumentStatus_Name) AS To_Name,
         h.Status_Date, h.Reason, h.Is_System, h.create_at, h.create_by, h.create_userid
    FROM hubtrade.whdocument_status_history h
    LEFT JOIN hubtrade.documentstatus_base bf ON bf.DocumentStatus_Code = h.From_Code
    LEFT JOIN hubtrade.documenttype_status_names nf ON nf.DocumentType_Id = v_view_id AND nf.Status_Code = h.From_Code
    JOIN hubtrade.documentstatus_base bt ON bt.DocumentStatus_Code = h.To_Code
    LEFT JOIN hubtrade.documenttype_status_names nt ON nt.DocumentType_Id = v_view_id AND nt.Status_Code = h.To_Code
   WHERE h.WhDocument_Id = p_id
   ORDER BY h.History_Id;

  SELECT x.To_Code, IFNULL(n.Status_Name, b.DocumentStatus_Name) AS To_Name, b.DocumentStatus_Order
    FROM hubtrade.documenttype_transitions x
    JOIN hubtrade.documentstatus_base b ON b.DocumentStatus_Code = x.To_Code
    LEFT JOIN hubtrade.documenttype_status_names n ON n.DocumentType_Id = v_view_id AND n.Status_Code = x.To_Code
   WHERE x.DocumentType_Id = v_view_id
     AND x.From_Code = v_code
     AND x.Is_System = 0
   ORDER BY b.DocumentStatus_Order;

  SELECT b.DocumentStatus_Code AS Status_Code,
         IFNULL(n.Status_Name, b.DocumentStatus_Name) AS Status_Name,
         b.DocumentStatus_Short AS Status_Short, b.DocumentStatus_Order,
         NOT EXISTS (SELECT 1 FROM hubtrade.documenttype_transitions f
                      WHERE f.From_Code = b.DocumentStatus_Code
                        AND (f.DocumentType_Id = v_type_id
                             OR f.DocumentType_Id IN (SELECT o.DocumentType_Id FROM hubtrade.documenttypes o
                                                       WHERE o.Base_Type_Id = v_type_id))) AS Is_Final
    FROM hubtrade.documentstatus_base b
    LEFT JOIN hubtrade.documenttype_status_names n ON n.DocumentType_Id = v_view_id AND n.Status_Code = b.DocumentStatus_Code
   WHERE b.DocumentStatus_Code = v_code
      OR EXISTS (SELECT 1 FROM hubtrade.documenttype_transitions x
                  WHERE (x.DocumentType_Id = v_view_id
                         OR x.DocumentType_Id IN (SELECT o.DocumentType_Id FROM hubtrade.documenttypes o
                                                   WHERE o.Base_Type_Id = v_view_id))
                    AND (x.From_Code = b.DocumentStatus_Code OR x.To_Code = b.DocumentStatus_Code))
   ORDER BY b.DocumentStatus_Order;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`WhDoc_RevertStatus`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDoc_RevertStatus`(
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
      FROM hubtrade.wh_documents l
      JOIN hubtrade.whdocument_status_history h
        ON h.History_Id = (SELECT MAX(x.History_Id) FROM hubtrade.whdocument_status_history x
                            WHERE x.WhDocument_Id = l.WhDocument_Id)
     WHERE l.WhDocument_Id <> p_id
       AND (l.Basis_Id = p_id
            OR l.WhDocument_Id = (SELECT d.Basis_Id FROM hubtrade.wh_documents d WHERE d.WhDocument_Id = p_id));
  DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = 1;

  DROP TEMPORARY TABLE IF EXISTS tmp_wh_revert;
  CREATE TEMPORARY TABLE tmp_wh_revert (
    WhDocument_Id INT NOT NULL, Action CHAR(1) NOT NULL, History_Id INT NULL, From_Code VARCHAR(30) NULL);

  SELECT 1, d.Status_Code INTO v_found, v_code
    FROM hubtrade.wh_documents d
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
    FROM hubtrade.whdocument_status_history h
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
  DELETE d FROM hubtrade.wh_documents d
    JOIN tmp_wh_revert t ON t.WhDocument_Id = d.WhDocument_Id AND t.Action = 'D';
  SET @ht_installer = NULL;

  -- Откат переходов: удалить запись истории, статус — «из», дата — предыдущей записи
  DELETE h FROM hubtrade.whdocument_status_history h
    JOIN tmp_wh_revert t ON t.History_Id = h.History_Id AND t.Action = 'U';

  UPDATE hubtrade.wh_documents d
    JOIN tmp_wh_revert t ON t.WhDocument_Id = d.WhDocument_Id AND t.Action = 'U'
     SET d.Status_Code   = t.From_Code,
         d.Status_Date   = (SELECT h.Status_Date FROM hubtrade.whdocument_status_history h
                             WHERE h.WhDocument_Id = d.WhDocument_Id
                             ORDER BY h.History_Id DESC LIMIT 1),
         d.update_at     = NOW(),
         d.update_by     = p_user_by,
         d.update_userid = NULLIF(p_user_id, 0);

  SELECT t.WhDocument_Id, t.Action FROM tmp_wh_revert t ORDER BY (t.WhDocument_Id <> p_id), t.WhDocument_Id;
  DROP TEMPORARY TABLE IF EXISTS tmp_wh_revert;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`WhDoc_SetStatus`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDoc_SetStatus`(
  IN p_id            INT,
  IN p_view_id       INT,
  IN p_expected_code VARCHAR(30),
  IN p_to_code       VARCHAR(30),
  IN p_date          DATETIME,
  IN p_reason        TEXT,
  IN p_user_id       INT,
  IN p_user_by       VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Перевод складского документа в другой статус пользователем
-- (одна операция — один переход).
--   p_view_id       — представление, из формы которого меняется статус.
--   p_expected_code — статус, который видел пользователь; на сервере
--                     другой — ошибка, ничего не пишется.
--   Проверки и запись — WhDoc__ApplyStatus. Затем перемещение:
--   * «Отгрузка на другой склад» → CONFIRMED: создаётся «Прием с другого
--     склада» в CONFIRMED (WhDoc__CreateTransferIn);
--   * «Отгрузка на другой склад» из CONFIRMED → DRAFT / CANCELLED:
--     ожидающая приемка → CANCELLED (системой);
--   * «Прием с другого склада» → EXECUTED / REJECTED: отгрузка-основание
--     → тот же статус (системой, с той же датой и причиной).
--   * Своей транзакции нет: вызывается в транзакции репозитория.
-- Используется: WhDocumentRepository.SetStatusAsync
-- ---------------------------------------------------------------------
  DECLARE v_code      VARCHAR(30);
  DECLARE v_type_code VARCHAR(100);
  DECLARE v_basis_id  INT;
  DECLARE v_date      DATETIME;
  DECLARE v_in_id     INT;
  DECLARE v_in_type   INT;

  SELECT d.Status_Code, t.DocumentType_Code, d.Basis_Id INTO v_code, v_type_code, v_basis_id
    FROM hubtrade.wh_documents d
    JOIN hubtrade.documenttypes t ON t.DocumentType_Id = d.DocumentType_Id
   WHERE d.WhDocument_Id = p_id
     FOR UPDATE;

  IF v_code IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;
  IF NOT (v_code <=> p_expected_code) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Статус документа изменён другим пользователем. Обновите данные';
  END IF;

  CALL hubtrade.WhDoc__ApplyStatus(p_id, p_view_id, p_to_code, p_date, p_reason, 0, p_user_id, p_user_by);

  SELECT d.Status_Date INTO v_date FROM hubtrade.wh_documents d WHERE d.WhDocument_Id = p_id;

  IF v_type_code = 'Order_TransferOut' THEN
    IF p_to_code = 'CONFIRMED' THEN
      CALL hubtrade.WhDoc__CreateTransferIn(p_id, v_date, p_user_id, p_user_by, v_in_id);
    ELSEIF v_code = 'CONFIRMED' AND p_to_code IN ('DRAFT', 'CANCELLED') THEN
      SELECT t.DocumentType_Id INTO v_in_type
        FROM hubtrade.documenttypes t WHERE t.DocumentType_Code = 'Order_TransferIn';
      SELECT MIN(d.WhDocument_Id) INTO v_in_id
        FROM hubtrade.wh_documents d
       WHERE d.Basis_Id = p_id AND d.DocumentType_Id = v_in_type AND d.Status_Code = 'CONFIRMED';
      IF v_in_id IS NOT NULL THEN
        CALL hubtrade.WhDoc__ApplyStatus(v_in_id, v_in_type, 'CANCELLED', v_date, NULL, 1, p_user_id, p_user_by);
      END IF;
    END IF;
  ELSEIF v_type_code = 'Order_TransferIn' AND p_to_code IN ('EXECUTED', 'REJECTED') AND v_basis_id IS NOT NULL THEN
    CALL hubtrade.WhDoc__ApplyStatus(v_basis_id, NULL, p_to_code, v_date, p_reason, 1, p_user_id, p_user_by);
  END IF;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`WhDoc_Update`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDoc_Update`(
  IN p_id                 INT,
  IN p_mask               TEXT,
  IN p_number             VARCHAR(50),
  IN p_date               DATE,
  IN p_date_operation     DATETIME,
  IN p_reserve_date_from  DATE,
  IN p_reserve_date_to    DATE,
  IN p_contragent_from_id INT,
  IN p_contragent_to_id   INT,
  IN p_via_contragent_id  INT,
  IN p_location_from_id   INT,
  IN p_location_to_id     INT,
  IN p_is_own_transfer    TINYINT,
  IN p_contract_id        INT,
  IN p_request_id         INT,
  IN p_basis_id           INT,
  IN p_currency_id        INT,
  IN p_comment            TEXT,
  IN p_user_id            INT,
  IN p_user_by            VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Изменение заголовка складского документа.
--   p_mask — изменяемые поля через запятую, имена как в proto WhDocument:
--     number, date, date_operation, reserve_date_from, reserve_date_to,
--     contragent_from, contragent_to,
--     via_contragent, location_from, location_to, is_own_transfer, contract,
--     request, basis, currency, comment.
--   Пустая маска: поля не меняются, только проверка статуса и отметка
--   об изменении (так вызывается при замене строк).
--   * Изменять можно только документ в статусе DRAFT. Исключения:
--     via_contragent («через кого») можно менять и в CONFIRMED (кладовщик
--     указывает при исполнении ордера); пустая маска (отметка об изменении
--     при изменении мест хранения в строках) — и в CONFIRMED / INPROCESS.
--   * При смене склада места хранения строк, которые ему не принадлежат,
--     очищаются.
--   * Даты брони: начало не позже окончания (с учётом неизменяемой даты).
--   * Тип и статус здесь не меняются (статус — WhDoc_SetStatus).
--   * Заявка должна быть документом типа 'Request_%'. Если после
--     изменения контракта нет, а заявка есть, контракт берётся из заявки.
--   * 0 в ссылках считается NULL.
--   * Своей транзакции нет: вызывается в транзакции репозитория.
-- Используется: WhDocumentRepository.UpdateAsync
-- ---------------------------------------------------------------------
  DECLARE v_mask      TEXT DEFAULT REPLACE(IFNULL(p_mask, ''), ' ', '');
  DECLARE v_code      VARCHAR(30);
  DECLARE v_found     INT DEFAULT 0;
  DECLARE v_only_via  TINYINT;
  DECLARE v_res_from  DATE;
  DECLARE v_res_to    DATE;
  DECLARE v_loc_from  INT;
  DECLARE v_loc_to    INT;

  SELECT 1, d.Status_Code, d.Reserve_Date_From, d.Reserve_Date_To
    INTO v_found, v_code, v_res_from, v_res_to
    FROM hubtrade.wh_documents d
   WHERE d.WhDocument_Id = p_id
     FOR UPDATE;

  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;

  SET v_only_via = (v_mask = 'via_contragent');
  IF NOT (v_code = 'DRAFT' OR (v_only_via AND v_code = 'CONFIRMED')
          OR (v_mask = '' AND v_code IN ('CONFIRMED', 'INPROCESS'))) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Изменять можно только документ в статусе DRAFT';
  END IF;
  IF FIND_IN_SET('date', v_mask) AND p_date IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указана дата документа';
  END IF;
  IF FIND_IN_SET('reserve_date_from', v_mask) THEN SET v_res_from = p_reserve_date_from; END IF;
  IF FIND_IN_SET('reserve_date_to', v_mask) THEN SET v_res_to = p_reserve_date_to; END IF;
  IF v_res_from > v_res_to THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Дата начала брони позже даты окончания';
  END IF;
  IF FIND_IN_SET('request', v_mask) THEN
    CALL hubtrade.WhDoc__CheckRequest(NULLIF(p_request_id, 0));
  END IF;

  UPDATE hubtrade.wh_documents d
     SET d.WhDocument_Number        = IF(FIND_IN_SET('number', v_mask),          NULLIF(TRIM(p_number), ''),       d.WhDocument_Number),
         d.WhDocument_Date          = IF(FIND_IN_SET('date', v_mask),            p_date,                           d.WhDocument_Date),
         d.WhDocument_DateOperation = IF(FIND_IN_SET('date_operation', v_mask),  p_date_operation,                 d.WhDocument_DateOperation),
         d.Reserve_Date_From        = IF(FIND_IN_SET('reserve_date_from', v_mask), p_reserve_date_from,            d.Reserve_Date_From),
         d.Reserve_Date_To          = IF(FIND_IN_SET('reserve_date_to', v_mask),   p_reserve_date_to,              d.Reserve_Date_To),
         d.ContragentFrom_Id        = IF(FIND_IN_SET('contragent_from', v_mask), NULLIF(p_contragent_from_id, 0),  d.ContragentFrom_Id),
         d.ContragentTo_Id          = IF(FIND_IN_SET('contragent_to', v_mask),   NULLIF(p_contragent_to_id, 0),    d.ContragentTo_Id),
         d.ViaContragent_Id         = IF(FIND_IN_SET('via_contragent', v_mask),  NULLIF(p_via_contragent_id, 0),   d.ViaContragent_Id),
         d.LocationFrom_Id          = IF(FIND_IN_SET('location_from', v_mask),   NULLIF(p_location_from_id, 0),    d.LocationFrom_Id),
         d.LocationTo_Id            = IF(FIND_IN_SET('location_to', v_mask),     NULLIF(p_location_to_id, 0),      d.LocationTo_Id),
         d.IsOwnTransfer            = IF(FIND_IN_SET('is_own_transfer', v_mask), IFNULL(p_is_own_transfer, 0),     d.IsOwnTransfer),
         d.Contract_Id              = IF(FIND_IN_SET('contract', v_mask),        NULLIF(p_contract_id, 0),         d.Contract_Id),
         d.Request_Id               = IF(FIND_IN_SET('request', v_mask),         NULLIF(p_request_id, 0),          d.Request_Id),
         d.Basis_Id                 = IF(FIND_IN_SET('basis', v_mask),           NULLIF(p_basis_id, 0),            d.Basis_Id),
         d.CurrencyId               = IF(FIND_IN_SET('currency', v_mask),        NULLIF(p_currency_id, 0),         d.CurrencyId),
         d.WhDocument_Comment       = IF(FIND_IN_SET('comment', v_mask),         NULLIF(p_comment, ''),            d.WhDocument_Comment),
         d.update_at     = NOW(),
         d.update_by     = p_user_by,
         d.update_userid = NULLIF(p_user_id, 0)
   WHERE d.WhDocument_Id = p_id;

  -- места хранения строк, не принадлежащие новому складу, очищаются
  IF FIND_IN_SET('location_from', v_mask) OR FIND_IN_SET('location_to', v_mask) THEN
    SELECT d.LocationFrom_Id, d.LocationTo_Id INTO v_loc_from, v_loc_to
      FROM hubtrade.wh_documents d
     WHERE d.WhDocument_Id = p_id;

    UPDATE hubtrade.wh_document_lines l
      LEFT JOIN global_db.locations pf ON pf.location_id = l.PlaceFrom_Id
      LEFT JOIN global_db.locations pt ON pt.location_id = l.PlaceTo_Id
       SET l.PlaceFrom_Id = IF(l.PlaceFrom_Id IS NOT NULL
                               AND NOT (global_db.Location__WarehouseId(pf.location_ids) <=> v_loc_from), NULL, l.PlaceFrom_Id),
           l.PlaceTo_Id   = IF(l.PlaceTo_Id IS NOT NULL
                               AND NOT (global_db.Location__WarehouseId(pt.location_ids) <=> v_loc_to), NULL, l.PlaceTo_Id)
     WHERE l.WhDocument_Id = p_id
       AND (l.PlaceFrom_Id IS NOT NULL OR l.PlaceTo_Id IS NOT NULL);
  END IF;

  -- контракт из заявки, если своего нет
  UPDATE hubtrade.wh_documents d
    JOIN hubtrade.wh_documents r ON r.WhDocument_Id = d.Request_Id
     SET d.Contract_Id = r.Contract_Id
   WHERE d.WhDocument_Id = p_id
     AND d.Contract_Id IS NULL
     AND r.Contract_Id IS NOT NULL;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`WhDoc__ApplyStatus`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDoc__ApplyStatus`(
  IN p_id        INT,
  IN p_view_id   INT,
  IN p_to_code   VARCHAR(30),
  IN p_date      DATETIME,
  IN p_reason    TEXT,
  IN p_is_system TINYINT,
  IN p_user_id   INT,
  IN p_user_by   VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Служебная: один переход статуса складского документа, без синхронизации.
--   p_view_id — представление (тип документа или его ордер-представление);
--     0/NULL — тип документа.
--   * Переход должен быть в documenttype_transitions представления;
--     системный (Is_System = 1) — только при p_is_system = 1.
--   * Дата: NULL — сейчас; не позже текущего момента и не раньше даты
--     текущего статуса.
--   * REJECTED от пользователя — причина обязательна.
--   * Пишет статус в документ и строку истории.
--   * Своей транзакции нет.
-- Используется: WhDoc_SetStatus
-- ---------------------------------------------------------------------
  DECLARE v_type_id   INT;
  DECLARE v_view_id   INT;
  DECLARE v_view_base INT;
  DECLARE v_from      VARCHAR(30);
  DECLARE v_from_date DATETIME;
  DECLARE v_date      DATETIME DEFAULT IFNULL(p_date, NOW());
  DECLARE v_from_name VARCHAR(100);
  DECLARE v_to_name   VARCHAR(100);
  DECLARE v_msg       VARCHAR(255);

  SELECT d.DocumentType_Id, d.Status_Code, d.Status_Date INTO v_type_id, v_from, v_from_date
    FROM hubtrade.wh_documents d
   WHERE d.WhDocument_Id = p_id
     FOR UPDATE;

  IF v_type_id IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;

  SET v_view_id = IFNULL(NULLIF(p_view_id, 0), v_type_id);
  IF v_view_id <> v_type_id THEN
    SELECT t.Base_Type_Id INTO v_view_base
      FROM hubtrade.documenttypes t WHERE t.DocumentType_Id = v_view_id;
    IF NOT (v_view_base <=> v_type_id) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Представление не относится к типу документа';
    END IF;
  END IF;

  SELECT IFNULL(n.Status_Name, b.DocumentStatus_Name) INTO v_to_name
    FROM hubtrade.documentstatus_base b
    LEFT JOIN hubtrade.documenttype_status_names n
      ON n.DocumentType_Id = v_view_id AND n.Status_Code = b.DocumentStatus_Code
   WHERE b.DocumentStatus_Code = p_to_code;

  IF v_to_name IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неизвестный статус';
  END IF;

  IF p_to_code = v_from THEN
    SET v_msg = CONCAT('Документ уже в статусе «', v_to_name, '»');
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  IF NOT EXISTS (SELECT 1 FROM hubtrade.documenttype_transitions x
                  WHERE x.DocumentType_Id = v_view_id
                    AND x.From_Code = v_from
                    AND x.To_Code = p_to_code
                    AND (x.Is_System = 0 OR p_is_system = 1)) THEN
    SELECT IFNULL(n.Status_Name, b.DocumentStatus_Name) INTO v_from_name
      FROM hubtrade.documentstatus_base b
      LEFT JOIN hubtrade.documenttype_status_names n
        ON n.DocumentType_Id = v_view_id AND n.Status_Code = b.DocumentStatus_Code
     WHERE b.DocumentStatus_Code = v_from;
    SET v_msg = CONCAT('Переход из статуса «', IFNULL(v_from_name, v_from), '» в «', v_to_name, '» не разрешён');
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  IF v_date > NOW() THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Дата статуса позже текущего момента';
  END IF;
  IF v_date < v_from_date THEN
    SET v_msg = CONCAT('Дата статуса раньше даты текущего статуса (', DATE_FORMAT(v_from_date, '%d.%m.%Y %H:%i'), ')');
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;
  IF p_to_code = 'REJECTED' AND p_is_system = 0 AND IFNULL(TRIM(p_reason), '') = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Укажите причину отклонения';
  END IF;

  UPDATE hubtrade.wh_documents d
     SET d.Status_Code   = p_to_code,
         d.Status_Date   = v_date,
         d.update_at     = NOW(),
         d.update_by     = p_user_by,
         d.update_userid = NULLIF(p_user_id, 0)
   WHERE d.WhDocument_Id = p_id;

  INSERT INTO hubtrade.whdocument_status_history
         (WhDocument_Id, View_Type_Id, From_Code, To_Code, Status_Date, Reason, Is_System,
          create_at, create_by, create_userid)
  VALUES (p_id, v_view_id, v_from, p_to_code, v_date, NULLIF(TRIM(p_reason), ''), IFNULL(p_is_system, 0),
          NOW(), p_user_by, NULLIF(p_user_id, 0));
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`WhDoc__CheckLinePlaces`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDoc__CheckLinePlaces`(
  IN p_document_id   INT,
  IN p_place_from_id INT,      -- место отбора; NULL — не проверяется
  IN p_place_to_id   INT)      -- место приёмки; NULL — не проверяется
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: проверка мест хранения строки складского документа.
--   * Место отбора — место хранения (тип 3) склада-отправителя документа
--     (LocationFrom_Id), место приёмки — склада-получателя (LocationTo_Id).
-- Используется: WhDocLine_Create, WhDocLine_Update
-- ---------------------------------------------------------------------
  DECLARE v_loc_from INT;
  DECLARE v_loc_to   INT;
  DECLARE v_type     INT;
  DECLARE v_ids      VARCHAR(1000);
  DECLARE v_name     VARCHAR(250);
  DECLARE v_msg      VARCHAR(500);

  IF p_place_from_id IS NULL AND p_place_to_id IS NULL THEN
    -- проверять нечего
    SET v_msg = NULL;
  ELSE
    SELECT d.LocationFrom_Id, d.LocationTo_Id INTO v_loc_from, v_loc_to
      FROM hubtrade.wh_documents d
     WHERE d.WhDocument_Id = p_document_id;

    IF p_place_from_id IS NOT NULL THEN
      SET v_type = NULL;
      SELECT l.location_type, l.location_ids, l.location_name INTO v_type, v_ids, v_name
        FROM global_db.locations l
       WHERE l.location_id = p_place_from_id;

      IF v_type IS NULL OR v_type <> 3 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Место отбора должно быть местом хранения склада';
      END IF;
      IF v_loc_from IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Место отбора указать нельзя: в документе не указан склад отправителя';
      END IF;
      IF NOT (global_db.Location__WarehouseId(v_ids) <=> v_loc_from) THEN
        SET v_msg = CONCAT('Место «', v_name, '» не относится к складу отправителя');
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
      END IF;
    END IF;

    IF p_place_to_id IS NOT NULL THEN
      SET v_type = NULL;
      SELECT l.location_type, l.location_ids, l.location_name INTO v_type, v_ids, v_name
        FROM global_db.locations l
       WHERE l.location_id = p_place_to_id;

      IF v_type IS NULL OR v_type <> 3 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Место приёмки должно быть местом хранения склада';
      END IF;
      IF v_loc_to IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Место приёмки указать нельзя: в документе не указан склад получателя';
      END IF;
      IF NOT (global_db.Location__WarehouseId(v_ids) <=> v_loc_to) THEN
        SET v_msg = CONCAT('Место «', v_name, '» не относится к складу получателя');
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
      END IF;
    END IF;
  END IF;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`WhDoc__CheckRequest`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDoc__CheckRequest`(IN p_request_id INT)
begin
-- ---------------------------------------------------------------------
-- Служебная: проверяет, что документ p_request_id существует и является
-- заявкой (код типа начинается с 'Request_'). NULL — заявки нет, проверка
-- не нужна.
-- Используется: WhDoc_Create, WhDoc_Update
-- ---------------------------------------------------------------------
  IF p_request_id IS NOT NULL AND NOT EXISTS (
       SELECT 1
         FROM hubtrade.wh_documents r
         JOIN hubtrade.documenttypes t ON t.DocumentType_Id = r.DocumentType_Id
        WHERE r.WhDocument_Id = p_request_id
          AND t.DocumentType_Code LIKE 'Request\_%') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ, указанный как заявка, не найден или не является заявкой';
  END IF;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`WhDoc__CreateTransferIn`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDoc__CreateTransferIn`(
  IN  p_out_id  INT,
  IN  p_date    DATETIME,
  IN  p_user_id INT,
  IN  p_user_by VARCHAR(50),
  OUT p_id      INT)
begin
-- ---------------------------------------------------------------------
-- Служебная: «Прием с другого склада» по подтверждённой «Отгрузке на
-- другой склад» p_out_id.
--   * Копия шапки и строк (с местами хранения), Basis_Id = отгрузка, сразу в CONFIRMED с датой
--     подтверждения отгрузки (история: создание системой).
--   * У отгрузки может быть одна активная (CONFIRMED) приемка; есть — ошибка.
--   * Своей транзакции нет.
-- Используется: WhDoc_SetStatus
-- ---------------------------------------------------------------------
  DECLARE v_in_type INT;

  SELECT t.DocumentType_Id INTO v_in_type
    FROM hubtrade.documenttypes t WHERE t.DocumentType_Code = 'Order_TransferIn';
  IF v_in_type IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Нет типа документа Order_TransferIn';
  END IF;

  IF EXISTS (SELECT 1 FROM hubtrade.wh_documents d
              WHERE d.Basis_Id = p_out_id AND d.DocumentType_Id = v_in_type AND d.Status_Code = 'CONFIRMED') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'По отгрузке уже есть приемка, ожидающая исполнения';
  END IF;

  INSERT INTO hubtrade.wh_documents
         (DocumentType_Id, Status_Code, Status_Date, WhDocument_Number, WhDocument_Date,
          WhDocument_DateOperation, ContragentFrom_Id, ContragentTo_Id, ViaContragent_Id,
          LocationFrom_Id, LocationTo_Id, IsOwnTransfer, Contract_Id, Request_Id,
          Basis_Id, CurrencyId, WhDocument_Comment,
          create_at, create_by, create_userid)
  SELECT v_in_type, 'CONFIRMED', p_date, d.WhDocument_Number, d.WhDocument_Date,
         d.WhDocument_DateOperation, d.ContragentFrom_Id, d.ContragentTo_Id, d.ViaContragent_Id,
         d.LocationFrom_Id, d.LocationTo_Id, d.IsOwnTransfer, d.Contract_Id, NULL,
         d.WhDocument_Id, d.CurrencyId, d.WhDocument_Comment,
         NOW(), p_user_by, NULLIF(p_user_id, 0)
    FROM hubtrade.wh_documents d
   WHERE d.WhDocument_Id = p_out_id;
  SET p_id = LAST_INSERT_ID();

  INSERT INTO hubtrade.whdocument_status_history
         (WhDocument_Id, View_Type_Id, From_Code, To_Code, Status_Date, Is_System, create_at, create_by, create_userid)
  VALUES (p_id, v_in_type, NULL, 'CONFIRMED', p_date, 1, NOW(), p_user_by, NULLIF(p_user_id, 0));

  INSERT INTO hubtrade.wh_document_lines
         (WhDocument_Id, WhDocLine_Order, MGoodGroupId, WhDocLine_Name, UnitId,
          WhDocLine_Qty, WhDocLine_Price, WhDocLine_Amount, WhDocLine_VatPrc,
          WhDocLine_SumVat, WhDocLine_Sum, WhDocLine_Comment, PlaceFrom_Id, PlaceTo_Id,
          create_at, create_by, create_userid)
  SELECT p_id, l.WhDocLine_Order, l.MGoodGroupId, l.WhDocLine_Name, l.UnitId,
         l.WhDocLine_Qty, l.WhDocLine_Price, l.WhDocLine_Amount, l.WhDocLine_VatPrc,
         l.WhDocLine_SumVat, l.WhDocLine_Sum, l.WhDocLine_Comment, l.PlaceFrom_Id, l.PlaceTo_Id,
         NOW(), p_user_by, NULLIF(p_user_id, 0)
    FROM hubtrade.wh_document_lines l
   WHERE l.WhDocument_Id = p_out_id
   ORDER BY l.WhDocLine_Order, l.WhDocLine_Id;
END$$
DELIMITER ;

SET SESSION sql_mode = 'STRICT_TRANS_TABLES,NO_ENGINE_SUBSTITUTION';

DROP PROCEDURE IF EXISTS hubtrade.`AddNewRole`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`AddNewRole`(IN _Name varchar(100))
BEGIN
  INSERT INTO roles
  SET Role_Name = _Name;

  SELECT
    *
  FROM roles
  WHERE Role_Id = LAST_INSERT_ID();
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`AddRightObject`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`AddRightObject`(IN _ParentId int, IN _Name varchar(1000), IN _Code varchar(100))
BEGIN
  INSERT INTO right_objects
  SET Right_Object_ParentId = _ParentId,
      Right_Object_Name = _Name,
      Right_Object_Code = _Code;
  
  CALL SetParentsIds4RightObjects(LAST_INSERT_ID());

  SELECT
    *
  FROM right_objects
  WHERE Right_Object_Id = LAST_INSERT_ID();
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`AddSubjectRole`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`AddSubjectRole`(IN _Id int, IN _RoleId int)
BEGIN
  INSERT INTO subject_roles
  SET Right_Subject_Id = _Id,
      Role_Id = _RoleId;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`CopyRoleRights`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`CopyRoleRights`(IN _SourceId int, IN _DestId int)
BEGIN

  INSERT INTO role_rights (Role_Id, Right_Object_Id, Right_Values_Value)
    SELECT
      _DestId AS Role_Id,
      Right_Object_Id,
      Right_Values_Value
    FROM role_rights
    WHERE Role_Id = _SourceId;

END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`DeleteRightObject`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DeleteRightObject`(IN _Id int)
BEGIN
  DELETE
    FROM right_objects
  WHERE Right_Object_Id = _Id
    OR Right_Object_ParentId = _Id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`DeleteRole`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DeleteRole`(IN _Id int)
BEGIN
  DELETE
    FROM `roles`
  WHERE Role_Id = _Id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`DeleteSubject`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DeleteSubject`(IN _Id int)
BEGIN
  DELETE
    FROM right_subjects
  WHERE Subject_Id = _Id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`DeleteSubjectRole`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DeleteSubjectRole`(IN _Id int, IN _RoleId int)
BEGIN
  DELETE
    FROM subject_roles
  WHERE Right_Subject_Id = _Id
    AND Role_Id = _RoleId;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`EditRightObject`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`EditRightObject`(IN _Id int, IN _ParentId int, IN _Name varchar(100), IN _Code varchar(100), IN _CheckAndApproveEnable tinyint(1))
BEGIN
  UPDATE right_objects
  SET Right_Object_ParentId = _ParentId,
      Right_Object_Name = _Name,
      Right_Object_Code = _Code,
      Right_Object_CheckAndApproveEnable = _CheckAndApproveEnable
  WHERE Right_Object_Id = _Id;

  CALL SetParentsIds4RightObjects(_Id);
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`EditSubject`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`EditSubject`(IN _Id int, IN _IsAdmin tinyint(1))
BEGIN
  UPDATE right_subjects
  SET Subject_IsAdmin = _IsAdmin
  WHERE Subject_Id = _Id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`GetRightObjects`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`GetRightObjects`()
BEGIN
  SELECT
    *
  FROM right_objects ro
  ORDER BY ro.Right_Object_PathCode ASC;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`GetRightValues`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`GetRightValues`()
BEGIN
  SELECT
    *
  FROM right_values;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`GetRoleRights`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`GetRoleRights`(IN _Id int)
BEGIN
  IF EXISTS (SELECT
        *
      FROM roles
      WHERE Role_Id = _Id) = TRUE THEN
    SELECT
      ro.Right_Object_Id,
      ro.Right_Object_ParentId,
      ro.Right_Object_IsGroup,
      ro.Right_Object_Code,
      ro.Right_Object_PathCode,
      ro.Right_Object_Name,
      ro.Right_Object_CheckAndApproveEnable,
      IFNULL(rr.Role_Right_CheckValue, 0) AS CheckValue,
      IFNULL(rr.Role_Right_ApproveValue, 0) AS ApproveValue,
      IFNULL(rv.Right_Values_ValueDisplayName, (SELECT
          Right_Values_ValueDisplayName
        FROM right_values
        WHERE Right_Values_Value = 0)) AS Value
    FROM right_objects ro
      LEFT JOIN role_rights rr
        ON rr.Right_Object_Id = ro.Right_Object_Id
        AND rr.Role_Id = _Id
      LEFT JOIN right_values rv
        ON rv.Right_Values_Value = rr.Right_Values_Value
    ORDER BY ro.Right_Object_PathCode ASC;
  END IF;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`GetRoles`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`GetRoles`()
BEGIN
  SELECT
    *
  FROM roles ORDER BY Role_Id ASC;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`GetSubjectEditModel`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`GetSubjectEditModel`(IN _Id int)
BEGIN

  SELECT
    rs.Subject_Id AS Id,
    rs.Subject_UserId AS UserId,
    rs.Subject_IsAdmin AS IsAdmin
  FROM right_subjects rs
  WHERE rs.Subject_Id = _Id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`GetSubjectRoles`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`GetSubjectRoles`(IN _Id int)
BEGIN
  SELECT
    r.Role_Id,
    r.Role_Name,
    r.Role_Default,
    r.Role_Checked,
    r.Role_Approved,
    r.Role_CheckedBy,
    r.Role_ApprovedBy
  FROM subject_roles sr
    LEFT JOIN roles r
      ON r.Role_Id = sr.Role_Id
  WHERE sr.Right_Subject_Id = _Id AND sr.Role_Id IS NOT NULL;
END$$
DELIMITER ;

DROP FUNCTION IF EXISTS hubtrade.`IsDefaultRoleExists`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`IsDefaultRoleExists`(_ExcludeId int) RETURNS tinyint(1)
    NOT DETERMINISTIC
    CONTAINS SQL
    SQL SECURITY DEFINER
BEGIN
  DECLARE count int DEFAULT 0;

  IF _ExcludeId != -1 THEN
    SELECT
      COUNT(*) INTO count
    FROM roles
    WHERE Role_Default = 1
    AND Role_Id != _ExcludeId;
  ELSE
    SELECT
      COUNT(*) INTO count
    FROM roles
    WHERE Role_Default = 1;
  END IF;

  RETURN count > 0;
END$$
DELIMITER ;

DROP FUNCTION IF EXISTS hubtrade.`IsRightObjectCodeExists`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`IsRightObjectCodeExists`(_Code varchar(100), _ExcludeId int) RETURNS tinyint(1)
    NOT DETERMINISTIC
    CONTAINS SQL
    SQL SECURITY DEFINER
BEGIN
  DECLARE count int DEFAULT 0;

  IF _ExcludeId != -1 THEN
    SELECT
      COUNT(*) INTO count
    FROM right_objects
    WHERE Right_Object_Code = _Code
    AND Right_Object_Id != _ExcludeId;
  ELSE
    SELECT
      COUNT(*) INTO count
    FROM right_objects
    WHERE Right_Object_Code = _Code;
  END IF;

  RETURN count > 0;
END$$
DELIMITER ;

DROP FUNCTION IF EXISTS hubtrade.`IsRightObjectHasChilds`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`IsRightObjectHasChilds`(_Id int) RETURNS tinyint(1)
    NOT DETERMINISTIC
    CONTAINS SQL
    SQL SECURITY DEFINER
BEGIN
  DECLARE count int DEFAULT 0;

  SELECT
    COUNT(*) INTO count
  FROM right_objects ro
  WHERE ro.Right_Object_ParentId = _Id;

  RETURN count > 0;
END$$
DELIMITER ;

DROP FUNCTION IF EXISTS hubtrade.`IsRightObjectHasForeignKey`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`IsRightObjectHasForeignKey`(_Id int) RETURNS tinyint(1)
    NOT DETERMINISTIC
    CONTAINS SQL
    SQL SECURITY DEFINER
BEGIN
  DECLARE count int DEFAULT 0;

  SELECT
    COUNT(*) INTO count
  FROM role_rights
  WHERE Right_Object_Id = _Id;

  RETURN count > 0;
END$$
DELIMITER ;

DROP FUNCTION IF EXISTS hubtrade.`IsRightObjectNameExists`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`IsRightObjectNameExists`(_Name varchar(100), _ExcludeId int) RETURNS tinyint(1)
    NOT DETERMINISTIC
    CONTAINS SQL
    SQL SECURITY DEFINER
BEGIN
  DECLARE count int DEFAULT 0;

  IF _ExcludeId != -1 THEN
    SELECT
      COUNT(*) INTO count
    FROM right_objects
    WHERE Right_Object_Name = _Name
    AND Right_Object_Id != _ExcludeId;
  ELSE
    SELECT
      COUNT(*) INTO count
    FROM right_objects
    WHERE Right_Object_Name = _Name;
  END IF;

  RETURN count > 0;
END$$
DELIMITER ;

DROP FUNCTION IF EXISTS hubtrade.`IsRoleExists`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`IsRoleExists`(_Name varchar(100), _ExcludeId int) RETURNS tinyint(1)
    NOT DETERMINISTIC
    CONTAINS SQL
    SQL SECURITY DEFINER
BEGIN
  DECLARE count int DEFAULT 0;

  IF _ExcludeId != -1 THEN
    SELECT
      COUNT(*) INTO count
    FROM roles
    WHERE Role_Name = _Name
    AND Role_Id != _ExcludeId;
  ELSE
    SELECT
      COUNT(*) INTO count
    FROM roles
    WHERE Role_Name = _Name;
  END IF;

  RETURN count > 0;
END$$
DELIMITER ;

DROP FUNCTION IF EXISTS hubtrade.`IsSubjectExists`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`IsSubjectExists`(_Id int) RETURNS tinyint(1)
    NOT DETERMINISTIC
    CONTAINS SQL
    SQL SECURITY DEFINER
BEGIN

  DECLARE count int DEFAULT 0;

  SELECT
    COUNT(*) INTO count
  FROM right_subjects
  WHERE Subject_Id = _Id;

  RETURN count > 0;
END$$
DELIMITER ;

DROP FUNCTION IF EXISTS hubtrade.`IsSubjectRoleExists`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`IsSubjectRoleExists`(_SubjectId int, _RoleId int) RETURNS tinyint(1)
    NOT DETERMINISTIC
    CONTAINS SQL
    SQL SECURITY DEFINER
BEGIN
  DECLARE count int DEFAULT 0;

  SELECT
    COUNT(*) INTO count
  FROM subject_roles
  WHERE Right_Subject_Id = _SubjectId
  AND Role_Id = _RoleId;

  RETURN count > 0;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`MoveRightObject`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`MoveRightObject`(IN _Id int, IN _ParentId int)
BEGIN
  UPDATE right_objects ro
  SET ro.Right_Object_ParentId = _ParentId
  WHERE ro.Right_Object_Id = _Id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.`SetParentsIds4RightObjects`;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`SetParentsIds4RightObjects`(IN _RightObject_Id int)
BEGIN
  DECLARE _pIds text;
  DECLARE _PMCodes text;
  DECLARE _pid int;
  DECLARE _PMCode varchar(100);
  DECLARE _All bit;

  START TRANSACTION;

    SET _All = IF(_RightObject_Id IS NULL, 1, 0);

    IF _All THEN
      SELECT
        Right_Object_Id INTO _RightObject_Id
      FROM right_objects
      WHERE Right_Object_Id > IFNULL(_RightObject_Id, 0) LIMIT 1;
    END IF;

    WHILE _RightObject_Id IS NOT NULL DO
      SET _pIds = '';
      SET _PMCodes = '';
      SET _pid = _RightObject_Id;
      SET _PMCode = (SELECT
          Right_Object_Name
        FROM right_objects
        WHERE Right_Object_Id = _pid);
      WHILE IFNULL(_pid, 0) > 0 DO
        SET _pIds = CONCAT(_pid, ',', _pIds);
        SET _PMCodes = CONCAT(IFNULL(_PMCode, ""), '   /   ', IFNULL(_PMCodes, ""));
        SELECT
          Right_Object_ParentId INTO _pid
        FROM right_objects
        WHERE Right_Object_Id = _pid;
        SELECT
          Right_Object_Name INTO _PMCode
        FROM right_objects
        WHERE Right_Object_Id = _pid;
      END WHILE;

      IF LENGTH(_pIds) > 0 THEN
        SET _pIds = LEFT(_pIds, CHAR_LENGTH(_pIds) - 1);
        SET _PMCodes = LEFT(_PMCodes, CHAR_LENGTH(_PMCodes) - 1);
      END IF;

      UPDATE right_objects
      SET Right_Object_ParentIds = _pIds,
          Right_Object_PathCode = _PMCodes
      WHERE Right_Object_Id = _RightObject_Id;


      IF _All THEN
        IF NOT EXISTS (SELECT
              Right_Object_Id
            FROM right_objects
            WHERE Right_Object_Id > IFNULL(_RightObject_Id, 0) LIMIT 1) THEN
          SET _RightObject_Id = NULL;
        ELSE
          SELECT
            Right_Object_Id INTO _RightObject_Id
          FROM right_objects
          WHERE Right_Object_Id > IFNULL(_RightObject_Id, 0) LIMIT 1;
        END IF;
      ELSE
        SET _RightObject_Id = NULL;
      END IF;
    END WHILE;

  COMMIT;
END$$
DELIMITER ;

-- ---------------------------------------------------------------------
-- 3. global_db.Location_Merge: складские таблицы — в hubtrade
-- ---------------------------------------------------------------------
SET SESSION sql_mode = 'STRICT_TRANS_TABLES';
DROP PROCEDURE IF EXISTS global_db.Location_Merge;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Location_Merge`(
  IN p_main_id INT,     -- основной склад или место: остаётся
  IN p_ids     TEXT)    -- объединяемые с ним (через запятую): удаляются
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Объединение складов (тип 2) или мест хранения (тип 3) — необратимо.
--   * Объединять можно только записи одного типа: склад со складом,
--     место с местом; места — только внутри одного склада; место нельзя
--     объединить со своим предком или потомком.
--   * Склады нельзя объединить, пока между ними есть незавершённые
--     документы (статус не EXECUTED / REJECTED / CANCELLED).
--   * Вложенные места объединяемой записи переходят к основной. Если у
--     основной уже есть место с тем же наименованием или кратким
--     обозначением — объединение отклоняется со списком повторов
--     (сначала переименуйте или объедините эти места).
--   * Ссылки на объединяемую запись во всех таблицах (документы, остатки,
--     бухгалтерия и т.д.) переводятся на основную
--     (UpdatePlacesForeignKeys); строки точек остатков
--     wh_balance_register на одну дату по одному товару складываются.
--   * Объединяемая запись удаляется, пути пересчитываются.
-- Одна транзакция. Результат: строка основной записи.
-- Используется: LocationRepository.MergeAsync
-- ---------------------------------------------------------------------
  DECLARE v_ids       TEXT DEFAULT REPLACE(IFNULL(p_ids, ''), ' ', '');
  DECLARE v_type      INT DEFAULT NULL;
  DECLARE v_main_name VARCHAR(250);
  DECLARE v_main_ids  VARCHAR(1000);
  DECLARE v_msg       VARCHAR(2000);
  DECLARE v_id        INT;
  DECLARE v_done      INT DEFAULT FALSE;
  DECLARE cur CURSOR FOR
    SELECT DISTINCT j.id
      FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
     WHERE j.id <> p_main_id;
  DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = TRUE;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  IF v_ids = '' OR v_ids NOT REGEXP '^[0-9]+(,[0-9]+)*$' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указаны объединяемые склады или места';
  END IF;

  SELECT l.location_type, l.location_name, l.location_ids INTO v_type, v_main_name, v_main_ids
    FROM global_db.locations l
   WHERE l.location_id = p_main_id;

  IF v_type IS NULL OR v_type NOT IN (2, 3) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Основная запись должна быть складом или местом хранения';
  END IF;

  -- Объединяемые: есть, того же типа
  SELECT CONCAT('Не найдены записи: ', GROUP_CONCAT(j.id)) INTO v_msg
    FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
    LEFT JOIN global_db.locations l ON l.location_id = j.id
   WHERE l.location_id IS NULL
  HAVING COUNT(*) > 0;
  IF v_msg IS NOT NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  SELECT CONCAT(IF(v_type = 2, 'Со складом можно объединить только склады: ', 'С местом можно объединить только места хранения: '),
                GROUP_CONCAT(CONCAT('«', l.location_name, '»') SEPARATOR ', ')) INTO v_msg
    FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
    JOIN global_db.locations l ON l.location_id = j.id
   WHERE l.location_type <> v_type
  HAVING COUNT(*) > 0;
  IF v_msg IS NOT NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  IF v_type = 3 THEN
    -- Места: один склад, не предок и не потомок основного
    SELECT CONCAT('Объединять можно только места одного склада: ',
                  GROUP_CONCAT(CONCAT('«', l.location_name, '»') SEPARATOR ', ')) INTO v_msg
      FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
      JOIN global_db.locations l ON l.location_id = j.id
     WHERE NOT (global_db.Location__WarehouseId(l.location_ids) <=> global_db.Location__WarehouseId(v_main_ids))
    HAVING COUNT(*) > 0;
    IF v_msg IS NOT NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;

    SELECT CONCAT('Место нельзя объединить со своим предком или потомком: ',
                  GROUP_CONCAT(CONCAT('«', l.location_name, '»') SEPARATOR ', ')) INTO v_msg
      FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
      JOIN global_db.locations l ON l.location_id = j.id
     WHERE l.location_id <> p_main_id
       AND (FIND_IN_SET(p_main_id, l.location_ids) > 0 OR FIND_IN_SET(l.location_id, v_main_ids) > 0)
    HAVING COUNT(*) > 0;
    IF v_msg IS NOT NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;
  ELSE
    -- Склады: нет незавершённых документов между ними
    SELECT CONCAT('Между складами есть незавершённые документы: ',
                  GROUP_CONCAT(CONCAT('№ ', d.WhDocument_Number) SEPARATOR ', '),
                  '. Исполните или отмените их') INTO v_msg
      FROM hubtrade.wh_documents d
      JOIN JSON_TABLE(CONCAT('[', v_ids, ',', p_main_id, ']'), '$[*]' COLUMNS (id INT PATH '$')) a ON a.id = d.LocationFrom_Id
      JOIN JSON_TABLE(CONCAT('[', v_ids, ',', p_main_id, ']'), '$[*]' COLUMNS (id INT PATH '$')) b ON b.id = d.LocationTo_Id
     WHERE d.LocationFrom_Id <> d.LocationTo_Id
       AND IFNULL(d.Status_Code, '') NOT IN ('EXECUTED', 'REJECTED', 'CANCELLED')
    HAVING COUNT(*) > 0;
    IF v_msg IS NOT NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;
  END IF;

  -- Повторы наименований и КО среди вложенных мест после переноса
  SELECT CONCAT('У «', v_main_name, '» после объединения будут повторы мест: ',
                GROUP_CONCAT(DISTINCT CONCAT('«', c.location_name, '» (', IFNULL(c.location_code, ''), ')') SEPARATOR ', '),
                '. Сначала переименуйте или объедините эти места') INTO v_msg
    FROM global_db.locations c
    JOIN global_db.locations o
      ON o.location_id <> c.location_id
     AND o.location_type = 3
     AND (o.location_name = c.location_name OR o.location_code = c.location_code)
     AND (o.location_ParentId = p_main_id
          OR o.location_ParentId IN (SELECT j.id FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
                                      WHERE j.id <> p_main_id))
   WHERE c.location_type = 3
     AND c.location_ParentId IN (SELECT j.id FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
                                  WHERE j.id <> p_main_id)
  HAVING COUNT(*) > 0;
  IF v_msg IS NOT NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  START TRANSACTION;

  SET v_done = FALSE;          -- проверки выше (SELECT … INTO без строк) взводят обработчик NOT FOUND
  OPEN cur;
  merge_loop: LOOP
    FETCH cur INTO v_id;
    IF v_done THEN
      LEAVE merge_loop;
    END IF;

    -- Вложенные места — к основной записи
    UPDATE global_db.locations
       SET location_ParentId = p_main_id
     WHERE location_ParentId = v_id;

    -- Точки остатков на одну дату по одному товару: складываем в строку основной
    UPDATE hubtrade.wh_balance_register m
      JOIN hubtrade.wh_balance_register x
        ON x.Location_Id = v_id
       AND x.MGoodGroupId = m.MGoodGroupId
       AND x.BalanceReg_DateTime = m.BalanceReg_DateTime
       SET m.BalanceReg_Qty = m.BalanceReg_Qty + x.BalanceReg_Qty,
           m.BalanceReg_Sum = m.BalanceReg_Sum + x.BalanceReg_Sum
     WHERE m.Location_Id = p_main_id;

    DELETE x
      FROM hubtrade.wh_balance_register x
      JOIN hubtrade.wh_balance_register m
        ON m.Location_Id = p_main_id
       AND m.MGoodGroupId = x.MGoodGroupId
       AND m.BalanceReg_DateTime = x.BalanceReg_DateTime
     WHERE x.Location_Id = v_id;

    -- Все ссылки (кроме дерева locations) — на основную запись
    CALL global_db.UpdatePlacesForeignKeys(p_main_id, v_id);

    DELETE FROM global_db.locations WHERE location_id = v_id;
  END LOOP;
  CLOSE cur;

  CALL global_db.Location__RebuildPaths(p_main_id);

  COMMIT;

  SELECT * FROM global_db.locations WHERE location_id = p_main_id;
END$$
DELIMITER ;

SET SESSION sql_mode = @old_mode;
SET FOREIGN_KEY_CHECKS = @old_fk;
SET @ht_installer = NULL;

-- ---------------------------------------------------------------------
-- 4. Проверка (все разницы должны быть 0)
-- ---------------------------------------------------------------------

SELECT tbl, cwatis_rows, hubtrade_rows, cwatis_rows - hubtrade_rows AS diff FROM (
SELECT 'documentstatus_base' AS tbl, (SELECT COUNT(*) FROM cwatis.`documentstatus_base`) AS cwatis_rows, (SELECT COUNT(*) FROM hubtrade.`documentstatus_base`) AS hubtrade_rows
UNION ALL SELECT 'documenttypes' AS tbl, (SELECT COUNT(*) FROM cwatis.`documenttypes`) AS cwatis_rows, (SELECT COUNT(*) FROM hubtrade.`documenttypes`) AS hubtrade_rows
UNION ALL SELECT 'documentstatuses' AS tbl, (SELECT COUNT(*) FROM cwatis.`documentstatuses`) AS cwatis_rows, (SELECT COUNT(*) FROM hubtrade.`documentstatuses`) AS hubtrade_rows
UNION ALL SELECT 'documentstatus_transitions' AS tbl, (SELECT COUNT(*) FROM cwatis.`documentstatus_transitions`) AS cwatis_rows, (SELECT COUNT(*) FROM hubtrade.`documentstatus_transitions`) AS hubtrade_rows
UNION ALL SELECT 'documenttype_status_names' AS tbl, (SELECT COUNT(*) FROM cwatis.`documenttype_status_names`) AS cwatis_rows, (SELECT COUNT(*) FROM hubtrade.`documenttype_status_names`) AS hubtrade_rows
UNION ALL SELECT 'documenttype_transitions' AS tbl, (SELECT COUNT(*) FROM cwatis.`documenttype_transitions`) AS cwatis_rows, (SELECT COUNT(*) FROM hubtrade.`documenttype_transitions`) AS hubtrade_rows
UNION ALL SELECT 'templdocs' AS tbl, (SELECT COUNT(*) FROM cwatis.`templdocs`) AS cwatis_rows, (SELECT COUNT(*) FROM hubtrade.`templdocs`) AS hubtrade_rows
UNION ALL SELECT 'contracts' AS tbl, (SELECT COUNT(*) FROM cwatis.`contracts`) AS cwatis_rows, (SELECT COUNT(*) FROM hubtrade.`contracts`) AS hubtrade_rows
UNION ALL SELECT 'contractlines' AS tbl, (SELECT COUNT(*) FROM cwatis.`contractlines`) AS cwatis_rows, (SELECT COUNT(*) FROM hubtrade.`contractlines`) AS hubtrade_rows
UNION ALL SELECT 'contractdocs' AS tbl, (SELECT COUNT(*) FROM cwatis.`contractdocs`) AS cwatis_rows, (SELECT COUNT(*) FROM hubtrade.`contractdocs`) AS hubtrade_rows
UNION ALL SELECT 'contract_status_marks' AS tbl, (SELECT COUNT(*) FROM cwatis.`contract_status_marks`) AS cwatis_rows, (SELECT COUNT(*) FROM hubtrade.`contract_status_marks`) AS hubtrade_rows
UNION ALL SELECT 'employees' AS tbl, (SELECT COUNT(*) FROM cwatis.`employees`) AS cwatis_rows, (SELECT COUNT(*) FROM hubtrade.`employees`) AS hubtrade_rows
UNION ALL SELECT 'wh_documents' AS tbl, (SELECT COUNT(*) FROM cwatis.`wh_documents`) AS cwatis_rows, (SELECT COUNT(*) FROM hubtrade.`wh_documents`) AS hubtrade_rows
UNION ALL SELECT 'wh_document_lines' AS tbl, (SELECT COUNT(*) FROM cwatis.`wh_document_lines`) AS cwatis_rows, (SELECT COUNT(*) FROM hubtrade.`wh_document_lines`) AS hubtrade_rows
UNION ALL SELECT 'wh_balance_register' AS tbl, (SELECT COUNT(*) FROM cwatis.`wh_balance_register`) AS cwatis_rows, (SELECT COUNT(*) FROM hubtrade.`wh_balance_register`) AS hubtrade_rows
UNION ALL SELECT 'whdocument_status_history' AS tbl, (SELECT COUNT(*) FROM cwatis.`whdocument_status_history`) AS cwatis_rows, (SELECT COUNT(*) FROM hubtrade.`whdocument_status_history`) AS hubtrade_rows
UNION ALL SELECT 'right_values' AS tbl, (SELECT COUNT(*) FROM cwatis.`right_values`) AS cwatis_rows, (SELECT COUNT(*) FROM hubtrade.`right_values`) AS hubtrade_rows
UNION ALL SELECT 'right_objects' AS tbl, (SELECT COUNT(*) FROM cwatis.`right_objects`) AS cwatis_rows, (SELECT COUNT(*) FROM hubtrade.`right_objects`) AS hubtrade_rows
UNION ALL SELECT 'roles' AS tbl, (SELECT COUNT(*) FROM cwatis.`roles`) AS cwatis_rows, (SELECT COUNT(*) FROM hubtrade.`roles`) AS hubtrade_rows
UNION ALL SELECT 'right_subjects' AS tbl, (SELECT COUNT(*) FROM cwatis.`right_subjects`) AS cwatis_rows, (SELECT COUNT(*) FROM hubtrade.`right_subjects`) AS hubtrade_rows
UNION ALL SELECT 'role_rights' AS tbl, (SELECT COUNT(*) FROM cwatis.`role_rights`) AS cwatis_rows, (SELECT COUNT(*) FROM hubtrade.`role_rights`) AS hubtrade_rows
UNION ALL SELECT 'subject_roles' AS tbl, (SELECT COUNT(*) FROM cwatis.`subject_roles`) AS cwatis_rows, (SELECT COUNT(*) FROM hubtrade.`subject_roles`) AS hubtrade_rows
) x ORDER BY tbl;


SELECT (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS rc JOIN hubtrade.__ht_tables x ON x.t = rc.TABLE_NAME WHERE rc.CONSTRAINT_SCHEMA = 'cwatis') AS fk_cwatis,
       (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = 'hubtrade') AS fk_hubtrade,
       (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = 'hubtrade') AS routines_hubtrade_64,
       (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = 'hubtrade' AND TABLE_COLLATION <> 'utf8mb4_0900_ai_ci') AS tables_other_collation_0,
       (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = 'hubtrade' AND COLLATION_NAME IS NOT NULL AND COLLATION_NAME <> 'utf8mb4_0900_ai_ci') AS columns_other_collation_0;

DROP TABLE IF EXISTS hubtrade.__ht_tables;
