-- 49. Перенос каталога товаров global_db.rfr_goods_tree из fobos в HubTrade
--     с сохранением идентификаторов (MGoodGroupId).
--
--     На fobos ничего не меняется: данные только читаются mysqldump
--     (--single-transaction — согласованное чтение без блокировок).
--     Скрипт выполняется ТОЛЬКО на HubTrade (SATURN:3307).
--
--     Порядок:
--       1. Выполнить этот скрипт на HubTrade: создаётся схема fobos_import,
--          промежуточная таблица fobos_import.rfr_goods_tree (структура как
--          на fobos, без внешних ключей) и процедура fobos_import.Import_Goods.
--       2. Выгрузить данные с fobos (командная строка, не консоль mysql):
--            mysqldump -h fobos -P 3306 -u <пользователь> -p
--              --single-transaction --no-create-info --skip-triggers
--              --complete-insert --hex-blob --no-tablespaces
--              --set-gtid-purged=OFF --default-character-set=utf8mb4
--              global_db rfr_goods_tree > rfr_goods_tree_fobos.sql
--          (одной строкой). Пользователю fobos достаточно прав SELECT.
--       3. Загрузить выгрузку в промежуточную таблицу на HubTrade:
--            mysql -h SATURN -P 3307 -u <пользователь> -p
--              --default-character-set=utf8mb4 fobos_import < rfr_goods_tree_fobos.sql
--       4. Проверка без изменений:   CALL fobos_import.Import_Goods(0);
--          Перенос:                  CALL fobos_import.Import_Goods(1);
--       5. После проверки результата: DROP DATABASE fobos_import;
--
--     Что делает перенос (одна транзакция):
--       * записи fobos с новыми Id добавляются, с существующими — заменяются
--         значениями fobos (все общие колонки; price_section_id, которого на
--         fobos нет, не меняется);
--       * колонки fobos RWSFDepQnt, RWSTDepQnt, RWSResQnt, RWSTDepPLQNT
--         в HubTrade отсутствуют и не переносятся;
--       * записи, которых нет на fobos (удалены там), остаются — с их Id
--         ничего не конфликтует; список выдаёт проверка;
--       * перед переносом проверяются ссылки записей fobos на справочники
--         HubTrade (единицы, производители, торговые марки, ТН ВЭД, валюты,
--         правила количеств, гарантии, источники). Если чего-то нет —
--         перенос не выполняется;
--       * внешние ключи на время вставки выключаются (порядок родителей и
--         детей не важен), затем проверяется, что у всех записей есть
--         родитель; иначе откат.
--     Триггеров на rfr_goods_tree нет; триггеры не меняются.

CREATE DATABASE IF NOT EXISTS fobos_import CHARACTER SET utf8mb3 COLLATE utf8mb3_general_ci;

DROP TABLE IF EXISTS fobos_import.rfr_goods_tree;
CREATE TABLE fobos_import.rfr_goods_tree (
  MGoodGroupId int NOT NULL,
  Abbreviation varchar(50) NULL,
  MCode varchar(200) NULL,
  ParentId int NULL,
  ParentIds text NULL,
  ParentMCodes varchar(2000) NULL,
  IsGoodKind bit(1) NULL,
  IsGood bit(1) NULL,
  IsWork tinyint NULL,
  IsService bit(1) NULL,
  UnitId int NULL,
  ProducerGoodCode varchar(250) NULL,
  OurGoodCode varchar(250) NULL,
  Name varchar(4000) NULL,
  PLName varchar(255) NULL,
  QtyForPrice_Purchase_Global decimal(20,2) NULL,
  Crn_Purchase_Global int NULL,
  Price_PurchaseCrn_Global0 decimal(20,4) NULL,
  DiscountBase_Purchase_Prc_Global decimal(5,2) NULL,
  Price_PurchaseCrn_Global decimal(20,4) NULL,
  Descript varchar(500) NULL,
  ProducerId int NULL,
  SupplierId int NULL,
  IsAbsoluteDisplay int NULL,
  IKPU varchar(50) NULL,
  CodeTNVEDId int NULL,
  RWSGroupId int NULL,
  RWSKindId int NULL,
  RWSGoodId int NULL,
  RWSUnitMCode varchar(10) NULL,
  RWSFreeDepQnt int NULL,
  RWSTotalDepQnt int NULL,
  RWSFDepQnt int NULL,
  RWSTDepQnt int NULL,
  RWSResQnt int NULL,
  RWSTDepPLQNT int NULL,
  FromRWS bit(1) NULL,
  SourceId int NULL,
  IsHasRefInRWS tinyint NULL,
  ReplIds varchar(2000) NULL,
  State int NULL,
  WhoSetStatus int NULL,
  WhenSetStatus datetime NULL,
  UnitId_PL int NULL,
  Unit_direct tinyint NULL,
  Unit_coef decimal(10,2) NULL,
  GoodId int NULL,
  EnpQnt decimal(17,4) NULL,
  NdsQnt decimal(17,4) NULL,
  LastRequestDateTime datetime NULL,
  PL_Profit_Base_PRC decimal(5,2) NULL,
  Card_Show_Flag tinyint NULL,
  GoodTrademarkId int NULL,
  Inet_Source_Good varchar(255) NULL,
  goods3_quantitiesId int NULL,
  goods3_warranty_Id int NULL,
  PRIMARY KEY (MGoodGroupId)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_general_ci
  COMMENT='Промежуточная: global_db.rfr_goods_tree из fobos (скрипт 49)';

DROP PROCEDURE IF EXISTS fobos_import.Import_Goods;
DELIMITER $$
CREATE PROCEDURE fobos_import.Import_Goods(
  IN p_apply TINYINT)          -- 0 — только проверка; 1 — перенос
begin
-- ---------------------------------------------------------------------
-- Перенос каталога товаров из fobos_import.rfr_goods_tree (выгрузка fobos)
-- в global_db.rfr_goods_tree с сохранением Id. См. заголовок скрипта 49.
-- Результаты:
--   1) сводка: строк выгрузки, новых, заменяемых, только в HubTrade;
--   2) ссылки на отсутствующие в HubTrade справочники (должно быть пусто);
--   3) записи, которые есть только в HubTrade (остаются);
--   при p_apply = 1 — 4) итог переноса.
-- ---------------------------------------------------------------------
  DECLARE v_missing INT DEFAULT 0;
  DECLARE v_orphans INT DEFAULT 0;
  DECLARE v_rows    INT DEFAULT 0;
  DECLARE v_msg     VARCHAR(500);
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SET FOREIGN_KEY_CHECKS = 1;
    RESIGNAL;
  END;

  SELECT COUNT(*) INTO v_rows FROM fobos_import.rfr_goods_tree;
  IF v_rows = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Промежуточная таблица fobos_import.rfr_goods_tree пуста: загрузите выгрузку fobos';
  END IF;

  -- 1) сводка
  SELECT v_rows AS rows_fobos,
         (SELECT COUNT(*) FROM fobos_import.rfr_goods_tree s
           WHERE NOT EXISTS (SELECT 1 FROM global_db.rfr_goods_tree g WHERE g.MGoodGroupId = s.MGoodGroupId)) AS rows_new,
         (SELECT COUNT(*) FROM fobos_import.rfr_goods_tree s
            JOIN global_db.rfr_goods_tree g ON g.MGoodGroupId = s.MGoodGroupId) AS rows_replaced,
         (SELECT COUNT(*) FROM global_db.rfr_goods_tree g
           WHERE NOT EXISTS (SELECT 1 FROM fobos_import.rfr_goods_tree s WHERE s.MGoodGroupId = g.MGoodGroupId)) AS rows_only_hubtrade;

  -- 2) ссылки на отсутствующие справочники
  DROP TEMPORARY TABLE IF EXISTS fobos_import.tmp_missing;
  CREATE TEMPORARY TABLE fobos_import.tmp_missing (ref_column VARCHAR(64), ref_id INT, goods INT);

  INSERT INTO fobos_import.tmp_missing
  SELECT 'UnitId', s.UnitId, COUNT(*) FROM fobos_import.rfr_goods_tree s
   WHERE s.UnitId IS NOT NULL AND NOT EXISTS (SELECT 1 FROM global_db.rfr_units u WHERE u.UnitId = s.UnitId) GROUP BY s.UnitId
  UNION ALL
  SELECT 'UnitId_PL', s.UnitId_PL, COUNT(*) FROM fobos_import.rfr_goods_tree s
   WHERE s.UnitId_PL IS NOT NULL AND NOT EXISTS (SELECT 1 FROM global_db.rfr_units u WHERE u.UnitId = s.UnitId_PL) GROUP BY s.UnitId_PL
  UNION ALL
  SELECT 'ProducerId', s.ProducerId, COUNT(*) FROM fobos_import.rfr_goods_tree s
   WHERE s.ProducerId IS NOT NULL AND NOT EXISTS (SELECT 1 FROM global_db.m_subject m WHERE m.ID_M_SUBJ = s.ProducerId) GROUP BY s.ProducerId
  UNION ALL
  SELECT 'GoodTrademarkId', s.GoodTrademarkId, COUNT(*) FROM fobos_import.rfr_goods_tree s
   WHERE s.GoodTrademarkId IS NOT NULL AND NOT EXISTS (SELECT 1 FROM global_db.good_trademarks t WHERE t.Id = s.GoodTrademarkId) GROUP BY s.GoodTrademarkId
  UNION ALL
  SELECT 'CodeTNVEDId', s.CodeTNVEDId, COUNT(*) FROM fobos_import.rfr_goods_tree s
   WHERE s.CodeTNVEDId IS NOT NULL AND NOT EXISTS (SELECT 1 FROM global_db.rfr_tnvedcode c WHERE c.CodeId = s.CodeTNVEDId) GROUP BY s.CodeTNVEDId
  UNION ALL
  SELECT 'Crn_Purchase_Global', s.Crn_Purchase_Global, COUNT(*) FROM fobos_import.rfr_goods_tree s
   WHERE s.Crn_Purchase_Global IS NOT NULL AND NOT EXISTS (SELECT 1 FROM global_db.rfr_currency c WHERE c.CurrencyId = s.Crn_Purchase_Global) GROUP BY s.Crn_Purchase_Global
  UNION ALL
  SELECT 'goods3_quantitiesId', s.goods3_quantitiesId, COUNT(*) FROM fobos_import.rfr_goods_tree s
   WHERE s.goods3_quantitiesId IS NOT NULL AND NOT EXISTS (SELECT 1 FROM global_db.goods3_quantities q WHERE q.Id = s.goods3_quantitiesId) GROUP BY s.goods3_quantitiesId
  UNION ALL
  SELECT 'goods3_warranty_Id', s.goods3_warranty_Id, COUNT(*) FROM fobos_import.rfr_goods_tree s
   WHERE s.goods3_warranty_Id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM global_db.goods3_warranty w WHERE w.goods3_warranty_Id = s.goods3_warranty_Id) GROUP BY s.goods3_warranty_Id
  UNION ALL
  SELECT 'SourceId', s.SourceId, COUNT(*) FROM fobos_import.rfr_goods_tree s
   WHERE s.SourceId IS NOT NULL AND NOT EXISTS (SELECT 1 FROM refers.rfr_goods_tree_source r WHERE r.SourceId = s.SourceId) GROUP BY s.SourceId
  UNION ALL
  -- родитель должен быть в выгрузке или (если остаётся только в HubTrade) в HubTrade
  SELECT 'ParentId', s.ParentId, COUNT(*) FROM fobos_import.rfr_goods_tree s
   WHERE s.ParentId IS NOT NULL
     AND NOT EXISTS (SELECT 1 FROM fobos_import.rfr_goods_tree p WHERE p.MGoodGroupId = s.ParentId)
     AND NOT EXISTS (SELECT 1 FROM global_db.rfr_goods_tree g WHERE g.MGoodGroupId = s.ParentId)
   GROUP BY s.ParentId;

  SELECT COUNT(*) INTO v_missing FROM fobos_import.tmp_missing;
  SELECT ref_column, ref_id, goods AS goods_count FROM fobos_import.tmp_missing ORDER BY ref_column, ref_id;

  -- 3) записи только в HubTrade (на fobos удалены) — остаются
  SELECT g.MGoodGroupId, g.MCode, g.ParentId
    FROM global_db.rfr_goods_tree g
   WHERE NOT EXISTS (SELECT 1 FROM fobos_import.rfr_goods_tree s WHERE s.MGoodGroupId = g.MGoodGroupId)
   ORDER BY g.MGoodGroupId;

  IF p_apply = 1 THEN
    IF v_missing > 0 THEN
      SET v_msg = CONCAT('Перенос не выполнен: ссылок на отсутствующие в HubTrade записи справочников — ', v_missing,
                         ' (см. второй результат)');
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;

    START TRANSACTION;
    SET FOREIGN_KEY_CHECKS = 0;              -- родители и дети в любом порядке

    INSERT INTO global_db.rfr_goods_tree (
          MGoodGroupId,
          Abbreviation,
          MCode,
          ParentId,
          ParentIds,
          ParentMCodes,
          IsGoodKind,
          IsGood,
          IsWork,
          IsService,
          UnitId,
          ProducerGoodCode,
          OurGoodCode,
          Name,
          PLName,
          QtyForPrice_Purchase_Global,
          Crn_Purchase_Global,
          Price_PurchaseCrn_Global0,
          DiscountBase_Purchase_Prc_Global,
          Price_PurchaseCrn_Global,
          Descript,
          ProducerId,
          SupplierId,
          IsAbsoluteDisplay,
          IKPU,
          CodeTNVEDId,
          RWSGroupId,
          RWSKindId,
          RWSGoodId,
          RWSUnitMCode,
          RWSFreeDepQnt,
          RWSTotalDepQnt,
          FromRWS,
          SourceId,
          IsHasRefInRWS,
          ReplIds,
          State,
          WhoSetStatus,
          WhenSetStatus,
          UnitId_PL,
          Unit_direct,
          Unit_coef,
          GoodId,
          EnpQnt,
          NdsQnt,
          LastRequestDateTime,
          PL_Profit_Base_PRC,
          Card_Show_Flag,
          GoodTrademarkId,
          Inet_Source_Good,
          goods3_quantitiesId,
          goods3_warranty_Id)
    SELECT
          s.MGoodGroupId,
          s.Abbreviation,
          s.MCode,
          s.ParentId,
          s.ParentIds,
          s.ParentMCodes,
          s.IsGoodKind,
          s.IsGood,
          s.IsWork,
          s.IsService,
          s.UnitId,
          s.ProducerGoodCode,
          s.OurGoodCode,
          s.Name,
          s.PLName,
          s.QtyForPrice_Purchase_Global,
          s.Crn_Purchase_Global,
          s.Price_PurchaseCrn_Global0,
          s.DiscountBase_Purchase_Prc_Global,
          s.Price_PurchaseCrn_Global,
          s.Descript,
          s.ProducerId,
          s.SupplierId,
          s.IsAbsoluteDisplay,
          s.IKPU,
          s.CodeTNVEDId,
          s.RWSGroupId,
          s.RWSKindId,
          s.RWSGoodId,
          s.RWSUnitMCode,
          s.RWSFreeDepQnt,
          s.RWSTotalDepQnt,
          s.FromRWS,
          s.SourceId,
          s.IsHasRefInRWS,
          s.ReplIds,
          s.State,
          s.WhoSetStatus,
          s.WhenSetStatus,
          s.UnitId_PL,
          s.Unit_direct,
          s.Unit_coef,
          s.GoodId,
          s.EnpQnt,
          s.NdsQnt,
          s.LastRequestDateTime,
          s.PL_Profit_Base_PRC,
          s.Card_Show_Flag,
          s.GoodTrademarkId,
          s.Inet_Source_Good,
          s.goods3_quantitiesId,
          s.goods3_warranty_Id
      FROM fobos_import.rfr_goods_tree s
    ON DUPLICATE KEY UPDATE
         Abbreviation = s.Abbreviation,
         MCode = s.MCode,
         ParentId = s.ParentId,
         ParentIds = s.ParentIds,
         ParentMCodes = s.ParentMCodes,
         IsGoodKind = s.IsGoodKind,
         IsGood = s.IsGood,
         IsWork = s.IsWork,
         IsService = s.IsService,
         UnitId = s.UnitId,
         ProducerGoodCode = s.ProducerGoodCode,
         OurGoodCode = s.OurGoodCode,
         Name = s.Name,
         PLName = s.PLName,
         QtyForPrice_Purchase_Global = s.QtyForPrice_Purchase_Global,
         Crn_Purchase_Global = s.Crn_Purchase_Global,
         Price_PurchaseCrn_Global0 = s.Price_PurchaseCrn_Global0,
         DiscountBase_Purchase_Prc_Global = s.DiscountBase_Purchase_Prc_Global,
         Price_PurchaseCrn_Global = s.Price_PurchaseCrn_Global,
         Descript = s.Descript,
         ProducerId = s.ProducerId,
         SupplierId = s.SupplierId,
         IsAbsoluteDisplay = s.IsAbsoluteDisplay,
         IKPU = s.IKPU,
         CodeTNVEDId = s.CodeTNVEDId,
         RWSGroupId = s.RWSGroupId,
         RWSKindId = s.RWSKindId,
         RWSGoodId = s.RWSGoodId,
         RWSUnitMCode = s.RWSUnitMCode,
         RWSFreeDepQnt = s.RWSFreeDepQnt,
         RWSTotalDepQnt = s.RWSTotalDepQnt,
         FromRWS = s.FromRWS,
         SourceId = s.SourceId,
         IsHasRefInRWS = s.IsHasRefInRWS,
         ReplIds = s.ReplIds,
         State = s.State,
         WhoSetStatus = s.WhoSetStatus,
         WhenSetStatus = s.WhenSetStatus,
         UnitId_PL = s.UnitId_PL,
         Unit_direct = s.Unit_direct,
         Unit_coef = s.Unit_coef,
         GoodId = s.GoodId,
         EnpQnt = s.EnpQnt,
         NdsQnt = s.NdsQnt,
         LastRequestDateTime = s.LastRequestDateTime,
         PL_Profit_Base_PRC = s.PL_Profit_Base_PRC,
         Card_Show_Flag = s.Card_Show_Flag,
         GoodTrademarkId = s.GoodTrademarkId,
         Inet_Source_Good = s.Inet_Source_Good,
         goods3_quantitiesId = s.goods3_quantitiesId,
         goods3_warranty_Id = s.goods3_warranty_Id;

    SET v_rows = ROW_COUNT();
    SET FOREIGN_KEY_CHECKS = 1;

    -- у всех записей каталога есть родитель
    SELECT COUNT(*) INTO v_orphans
      FROM global_db.rfr_goods_tree g
     WHERE g.ParentId IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM global_db.rfr_goods_tree p WHERE p.MGoodGroupId = g.ParentId);
    IF v_orphans > 0 THEN
      ROLLBACK;
      SET v_msg = CONCAT('Перенос отменён: записей каталога без родителя — ', v_orphans);
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;

    COMMIT;

    -- 4) итог (ROW_COUNT: 1 — добавлена, 2 — изменена, 0 — без изменений)
    SELECT v_rows AS row_count_insert_update,
           (SELECT COUNT(*) FROM global_db.rfr_goods_tree) AS rows_hubtrade,
           (SELECT MAX(MGoodGroupId) FROM global_db.rfr_goods_tree) AS max_id;
  END IF;
END$$
DELIMITER ;
