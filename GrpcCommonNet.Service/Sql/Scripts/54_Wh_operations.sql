-- =====================================================================
-- 54. Складские операции: таблица hubtrade.wh_operations
-- ---------------------------------------------------------------------
-- Операция — приход (+) или расход (-) товара на складе или месте хранения.
--   * Создаётся при переходе складского документа в EXECUTED, удаляется при
--     откате статуса; не редактируется. Бронь операций не создаёт.
--   * Location_Id — место хранения строки, а если оно не указано — склад.
--   * Одна строка документа даёт на одном месте не больше одной операции
--     (uq_whoper_line_location); перекладка внутри склада — две операции:
--     расход с одного места и приход на другое.
--   * Удаление документа удаляет его операции.
-- Остаток узла на момент T = последняя запись wh_balance_register узла с
-- датой <= T (нет — 0) + операции узла после неё и не позже T.
-- Остаток склада — сумма по дереву: склад и все его места хранения.
-- Поэтому запись регистра хранит СОБСТВЕННЫЙ остаток узла, без вложенных.
-- Скрипт только создаёт таблицу и уточняет комментарий в регистре;
-- процедуры и триггеры не меняются.
-- =====================================================================
SET NAMES utf8mb4;

CREATE TABLE hubtrade.wh_operations (
  Operation_Id       BIGINT        NOT NULL AUTO_INCREMENT COMMENT 'Идентификатор операции',
  Doc_Id             INT           NOT NULL COMMENT 'Документ (doc_registry)',
  WhDocLine_Id       INT           NOT NULL COMMENT 'Строка документа (wh_document_lines)',
  Location_Id        INT           NOT NULL COMMENT 'Место хранения, а если не указано — склад (global_db.locations)',
  MGoodGroupId       INT           NOT NULL COMMENT 'Товар (global_db.rfr_goods_tree)',
  Operation_DateTime DATETIME      NOT NULL COMMENT 'Дата проведения = дата статуса EXECUTED документа',
  Operation_Qty      DECIMAL(20,2) NOT NULL COMMENT 'Количество: приход +, расход -',
  Operation_Sum      DECIMAL(20,2)     NULL COMMENT 'Себестоимость в валюте учёта товара (второй этап)',
  create_at          DATETIME      NOT NULL COMMENT 'Когда проведено',
  create_by          VARCHAR(50)       NULL COMMENT 'Аббревиатура пользователя, который провёл',
  create_userid      INT               NULL COMMENT 'Id пользователя, который провёл',
  PRIMARY KEY (Operation_Id),
  UNIQUE KEY uq_whoper_line_location (WhDocLine_Id, Location_Id),
  KEY ix_whoper_location_good_dt (Location_Id, MGoodGroupId, Operation_DateTime),
  KEY ix_whoper_good_dt (MGoodGroupId, Operation_DateTime),
  KEY ix_whoper_doc (Doc_Id),
  CONSTRAINT fk_whoper_doc      FOREIGN KEY (Doc_Id)       REFERENCES hubtrade.doc_registry (Doc_Id) ON DELETE CASCADE,
  CONSTRAINT fk_whoper_line     FOREIGN KEY (WhDocLine_Id) REFERENCES hubtrade.wh_document_lines (WhDocLine_Id) ON DELETE CASCADE,
  CONSTRAINT fk_whoper_location FOREIGN KEY (Location_Id)  REFERENCES global_db.locations (location_id),
  CONSTRAINT fk_whoper_good     FOREIGN KEY (MGoodGroupId) REFERENCES global_db.rfr_goods_tree (MGoodGroupId),
  CONSTRAINT ck_whoper_qty      CHECK (Operation_Qty <> 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='Складские операции: приход и расход товара по складам и местам хранения';

ALTER TABLE hubtrade.wh_balance_register
  MODIFY COLUMN Location_Id INT NOT NULL
  COMMENT 'Склад или место на складе (global_db.locations); остаток — собственный, без вложенных мест';

-- Проверка
SHOW CREATE TABLE hubtrade.wh_operations;
