-- =====================================================================
-- Складские документы: реестр, строки, даты статусов.
-- Склад — место из global_db.locations: location_type = 2 (склад)
-- или место глубже него (ячейка, полка); это проверяют процедуры.
-- Используется: (процедуры складских документов — будут добавлены)
-- =====================================================================

CREATE TABLE IF NOT EXISTS cwatis.wh_documents (
  WhDocument_Id            INT          NOT NULL AUTO_INCREMENT COMMENT 'Идентификатор складского документа',
  DocumentType_Id          INT          NOT NULL COMMENT 'Тип документа (documenttypes)',
  DocumentStatus_Id        INT          NULL     COMMENT 'Текущий статус (documentstatuses); новый документ — DRAFT',
  WhDocument_Number        VARCHAR(50)  NULL     COMMENT 'Номер; пока вводится вручную',
  WhDocument_Date          DATE         NOT NULL COMMENT 'Дата документа',
  WhDocument_DateOperation DATETIME     NULL     COMMENT 'Дата операции: у ордера — дата проведения, у заявки — желаемая дата отгрузки',
  ContragentFrom_Id        INT          NULL     COMMENT 'Отправитель (global_db.m_subject)',
  ContragentTo_Id          INT          NULL     COMMENT 'Получатель (global_db.m_subject)',
  LocationFrom_Id          INT          NULL     COMMENT 'Склад или место на складе отправителя (global_db.locations)',
  LocationTo_Id            INT          NULL     COMMENT 'Склад или место на складе получателя (global_db.locations)',
  IsOwnTransfer            TINYINT(1)   NOT NULL DEFAULT 0 COMMENT 'Перемещение на собственный склад',
  Contract_Id              INT          NULL     COMMENT 'Контракт-основание (contracts); у ордера — контракт его заявки',
  Request_Id               INT          NULL     COMMENT 'Заявка-основание (wh_documents)',
  Basis_Id                 INT          NULL     COMMENT 'Документ-основание (wh_documents): ордер на бронь для расходного ордера, расходный ордер для приходного при перемещении',
  CurrencyId               INT          NULL     COMMENT 'Валюта сумм документа (global_db.rfr_currency)',
  WhDocument_Comment       TEXT         NULL     COMMENT 'Комментарий',
  create_at                DATETIME     NOT NULL COMMENT 'Дата ввода документа',
  create_by                VARCHAR(50)  NULL     COMMENT 'Аббревиатура пользователя, создавшего документ',
  create_userid            INT          NULL     COMMENT 'Id пользователя, создавшего документ',
  update_at                DATETIME     NULL     COMMENT 'Дата изменения',
  update_by                VARCHAR(50)  NULL     COMMENT 'Аббревиатура пользователя, изменившего документ',
  update_userid            INT          NULL     COMMENT 'Id пользователя, изменившего документ',
  PRIMARY KEY (WhDocument_Id),
  KEY ix_whdoc_type_date (DocumentType_Id, WhDocument_Date),
  KEY ix_whdoc_date (WhDocument_Date),
  KEY ix_whdoc_status (DocumentStatus_Id),
  KEY ix_whdoc_contract (Contract_Id),
  KEY ix_whdoc_request (Request_Id),
  KEY ix_whdoc_basis (Basis_Id),
  KEY ix_whdoc_from (ContragentFrom_Id),
  KEY ix_whdoc_to (ContragentTo_Id),
  KEY ix_whdoc_loc_from (LocationFrom_Id),
  KEY ix_whdoc_loc_to (LocationTo_Id),
  KEY ix_whdoc_currency (CurrencyId),
  CONSTRAINT fk_whdoc_type     FOREIGN KEY (DocumentType_Id)   REFERENCES cwatis.documenttypes (DocumentType_Id),
  CONSTRAINT fk_whdoc_status   FOREIGN KEY (DocumentStatus_Id) REFERENCES cwatis.documentstatuses (DocumentStatus_Id),
  CONSTRAINT fk_whdoc_from     FOREIGN KEY (ContragentFrom_Id) REFERENCES global_db.m_subject (ID_M_SUBJ),
  CONSTRAINT fk_whdoc_to       FOREIGN KEY (ContragentTo_Id)   REFERENCES global_db.m_subject (ID_M_SUBJ),
  CONSTRAINT fk_whdoc_loc_from FOREIGN KEY (LocationFrom_Id)   REFERENCES global_db.locations (location_id),
  CONSTRAINT fk_whdoc_loc_to   FOREIGN KEY (LocationTo_Id)     REFERENCES global_db.locations (location_id),
  CONSTRAINT fk_whdoc_contract FOREIGN KEY (Contract_Id)       REFERENCES cwatis.contracts (contract_id),
  CONSTRAINT fk_whdoc_request  FOREIGN KEY (Request_Id)        REFERENCES cwatis.wh_documents (WhDocument_Id),
  CONSTRAINT fk_whdoc_basis    FOREIGN KEY (Basis_Id)          REFERENCES cwatis.wh_documents (WhDocument_Id),
  CONSTRAINT fk_whdoc_currency FOREIGN KEY (CurrencyId)        REFERENCES global_db.rfr_currency (CurrencyId)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_general_ci
  COMMENT='Реестр складских документов';

CREATE TABLE IF NOT EXISTS cwatis.wh_document_lines (
  WhDocLine_Id       INT           NOT NULL AUTO_INCREMENT COMMENT 'Идентификатор строки',
  WhDocument_Id      INT           NOT NULL COMMENT 'Документ (wh_documents)',
  WhDocLine_Order    INT           NOT NULL COMMENT 'Порядковый номер строки (колонка №)',
  MGoodGroupId       INT           NOT NULL COMMENT 'Товар (global_db.rfr_goods_tree); артикул берётся из товара',
  WhDocLine_Name     VARCHAR(255)  NULL     COMMENT 'Наименование в строке документа',
  UnitId             INT           NULL     COMMENT 'Единица измерения (global_db.rfr_units)',
  WhDocLine_Qty      DECIMAL(20,2) NOT NULL DEFAULT 0 COMMENT 'Количество',
  WhDocLine_Price    DECIMAL(20,2) NULL     COMMENT 'Цена; правила сумм отложены',
  WhDocLine_Amount   DECIMAL(20,2) NULL     COMMENT 'Сумма без НДС',
  WhDocLine_VatPrc   DECIMAL(5,2)  NULL     COMMENT 'Процент НДС',
  WhDocLine_SumVat   DECIMAL(20,2) NULL     COMMENT 'Сумма НДС',
  WhDocLine_Sum      DECIMAL(20,2) NULL     COMMENT 'Сумма с НДС',
  WhDocLine_Comment  TEXT          NULL     COMMENT 'Комментарий к строке',
  create_at          DATETIME      NOT NULL COMMENT 'Дата создания строки',
  create_by          VARCHAR(50)   NULL     COMMENT 'Аббревиатура пользователя, создавшего строку',
  create_userid      INT           NULL     COMMENT 'Id пользователя, создавшего строку',
  update_at          DATETIME      NULL     COMMENT 'Дата изменения строки',
  update_by          VARCHAR(50)   NULL     COMMENT 'Аббревиатура пользователя, изменившего строку',
  update_userid      INT           NULL     COMMENT 'Id пользователя, изменившего строку',
  PRIMARY KEY (WhDocLine_Id),
  UNIQUE KEY uq_whdocline_order (WhDocument_Id, WhDocLine_Order),
  KEY ix_whdocline_good (MGoodGroupId),
  KEY ix_whdocline_unit (UnitId),
  CONSTRAINT fk_whdocline_doc  FOREIGN KEY (WhDocument_Id) REFERENCES cwatis.wh_documents (WhDocument_Id) ON DELETE CASCADE,
  CONSTRAINT fk_whdocline_good FOREIGN KEY (MGoodGroupId)  REFERENCES global_db.rfr_goods_tree (MGoodGroupId),
  CONSTRAINT fk_whdocline_unit FOREIGN KEY (UnitId)        REFERENCES global_db.rfr_units (UnitId)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_general_ci
  COMMENT='Строки складских документов';

CREATE TABLE IF NOT EXISTS cwatis.whdocument_status_marks (
  Mark_Id            INT         NOT NULL AUTO_INCREMENT,
  WhDocument_Id      INT         NOT NULL,
  DocumentStatus_Id  INT         NOT NULL,
  status_date        DATETIME    NULL     COMMENT 'Дата вступления статуса в силу; NULL — статус не установлен',
  create_at          DATETIME    NULL     COMMENT 'Когда документ переведён в статус (запись отметки)',
  create_by          VARCHAR(10) NULL     COMMENT 'Кто перевёл в статус: аббревиатура',
  create_userid      INT         NULL     COMMENT 'Кто перевёл в статус (refers.m_user)',
  update_at          DATETIME    NULL     COMMENT 'Когда последний раз изменена дата статуса',
  update_by          VARCHAR(10) NULL     COMMENT 'Кто изменил дату статуса: аббревиатура',
  update_userid      INT         NULL     COMMENT 'Кто изменил дату статуса (refers.m_user)',
  PRIMARY KEY (Mark_Id),
  UNIQUE KEY uq_whdoc_status (WhDocument_Id, DocumentStatus_Id),
  KEY ix_wsm_status (DocumentStatus_Id),
  KEY ix_wsm_user (create_userid),
  KEY ix_wsm_upd_user (update_userid),
  CONSTRAINT fk_wsm_doc      FOREIGN KEY (WhDocument_Id)     REFERENCES cwatis.wh_documents (WhDocument_Id) ON DELETE CASCADE,
  CONSTRAINT fk_wsm_status   FOREIGN KEY (DocumentStatus_Id) REFERENCES cwatis.documentstatuses (DocumentStatus_Id),
  CONSTRAINT fk_wsm_user     FOREIGN KEY (create_userid)     REFERENCES refers.m_user (UserId) ON DELETE SET NULL,
  CONSTRAINT fk_wsm_upd_user FOREIGN KEY (update_userid)     REFERENCES refers.m_user (UserId) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3
  COMMENT='Отметки статусов складского документа: по строке на каждый статус типа';
