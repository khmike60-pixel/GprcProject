CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Contragent_GetUsage`(
  IN  p_id    INT,
  OUT p_usage VARCHAR(1000))     -- где используется; NULL — нигде
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: где используется контрагент.
--   * Просматриваются все таблицы сервера с внешним ключом на m_subject,
--     в том числе других программ. Связи good_trademarks (CASCADE) и
--     cwatis (SET NULL) сервер при удалении не остановил бы.
--   * Ссылки без внешнего ключа: поставщик в строках контрактов и в товарах.
--   * Собственные данные контрагента (юрлицо, физлицо, подписанты, семья,
--     типы) использованием не считаются.
-- Используется: Contragent_Delete
-- ---------------------------------------------------------------------
  DECLARE v_schema VARCHAR(64);
  DECLARE v_table  VARCHAR(64);
  DECLARE v_column VARCHAR(64);
  DECLARE v_label  VARCHAR(200);
  DECLARE v_done   INT DEFAULT 0;
  DECLARE cur CURSOR FOR
    SELECT k.TABLE_SCHEMA, k.TABLE_NAME, k.COLUMN_NAME
      FROM information_schema.KEY_COLUMN_USAGE k
     WHERE k.REFERENCED_TABLE_SCHEMA = 'global_db'
       AND k.REFERENCED_TABLE_NAME = 'm_subject'
       AND NOT (k.TABLE_SCHEMA = 'global_db'
                AND k.TABLE_NAME IN ('m_entity', 'm_person', 'm_entity_signing', 'm_family', 'm_subject_and_types_rel'))
     ORDER BY k.TABLE_SCHEMA <> 'hubtrade', k.TABLE_SCHEMA <> 'global_db', k.TABLE_SCHEMA, k.TABLE_NAME;
  DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = 1;

  SET p_usage = NULL;
  SET @contragent_id = p_id;

  OPEN cur;
  read_loop: LOOP
    FETCH cur INTO v_schema, v_table, v_column;
    IF v_done THEN
      LEAVE read_loop;
    END IF;
    SET @contragent_found = 0;
    SET @contragent_sql = CONCAT('SELECT EXISTS (SELECT 1 FROM `', v_schema, '`.`', v_table, '` WHERE `', v_column,
                                 '` = ?) INTO @contragent_found');
    PREPARE stmt FROM @contragent_sql;
    EXECUTE stmt USING @contragent_id;
    DEALLOCATE PREPARE stmt;
    IF @contragent_found = 1 THEN
      SET v_label = CASE CONCAT(v_schema, '.', v_table)
                      WHEN 'hubtrade.doc_registry'      THEN 'документы'
                      WHEN 'hubtrade.wh_documents'      THEN 'складские документы («Через кого»)'
                      WHEN 'hubtrade.contracts'         THEN 'контракты'
                      WHEN 'hubtrade.employees'         THEN 'сотрудники'
                      WHEN 'global_db.m_bank_account'   THEN 'банковские счета'
                      WHEN 'global_db.rfr_goods_tree'   THEN 'товары (производитель)'
                      WHEN 'global_db.good_trademarks'  THEN 'торговые марки'
                      WHEN 'refers.m_oursubject'        THEN 'свои организации'
                      WHEN 'refers.m_user'              THEN 'пользователи'
                      ELSE CASE v_schema
                             WHEN 'bookkeep' THEN 'бухгалтерия'
                             WHEN 'salary'   THEN 'зарплата'
                             WHEN 'cwatis'   THEN 'прежняя программа (cwatis)'
                             ELSE CONCAT(v_schema, '.', v_table)
                           END
                    END;
      IF p_usage IS NULL THEN
        SET p_usage = v_label;
      ELSEIF INSTR(p_usage, v_label) = 0 AND CHAR_LENGTH(p_usage) < 700 THEN
        SET p_usage = CONCAT(p_usage, ', ', v_label);
      END IF;
    END IF;
  END LOOP;
  CLOSE cur;

  IF EXISTS (SELECT 1 FROM hubtrade.contractlines l WHERE l.SupplierId = CAST(p_id AS CHAR)) THEN
    SET p_usage = CONCAT_WS(', ', p_usage, 'строки контрактов (поставщик)');
  END IF;
  IF EXISTS (SELECT 1 FROM global_db.rfr_goods_tree g WHERE g.SupplierId = p_id) THEN
    SET p_usage = CONCAT_WS(', ', p_usage, 'товары (поставщик)');
  END IF;
END
