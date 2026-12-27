-- =====================================================================
-- Статусы документов: справочник базовых статусов, статусы типов,
-- переходы между статусами. Структура совпадает с таблицами на сервере.
--   * Базовые статусы (documentstatus_base) — коды, которые обрабатывает
--     программа; ведёт установщик.
--   * Статус типа (documentstatuses): код — ссылка на базовый статус или
--     NULL (небазовый статус, только для показа). Код уникален в пределах
--     типа, порядок уникален в пределах типа.
--   * Новый дочерний тип получает копию статусов и переходов родителя
--     (DocStatus__CopyFromParent); дальше копии независимы.
--   * Переходы (documentstatus_transitions): из статуса в статус внутри
--     одного типа; статус без переходов — финальный.
-- Используется: DocumentStatusRepository, процедуры DocStatus_*
-- =====================================================================
CREATE TABLE IF NOT EXISTS hubtrade.documentstatus_base (
  DocumentStatus_Code   VARCHAR(30)  NOT NULL COMMENT 'Код, который обрабатывает программа',
  Parent_Code           VARCHAR(30)  NULL     COMMENT 'Код родительского статуса; NULL — корень (DRAFT)',
  DocumentStatus_Name   VARCHAR(100) NOT NULL COMMENT 'Наименование по умолчанию',
  DocumentStatus_Short  VARCHAR(20)  NULL     COMMENT 'Краткое наименование по умолчанию',
  DocumentStatus_Order  INT          NOT NULL COMMENT 'Порядок по умолчанию',
  PRIMARY KEY (DocumentStatus_Code),
  KEY fk_docstatus_base_parent (Parent_Code),
  CONSTRAINT fk_docstatus_base_parent FOREIGN KEY (Parent_Code)
    REFERENCES hubtrade.documentstatus_base (DocumentStatus_Code) ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_general_ci
  COMMENT='Базовые статусы документов: коды, которые обрабатывает программа';

CREATE TABLE IF NOT EXISTS hubtrade.documentstatuses (
  DocumentStatus_Id     INT          NOT NULL AUTO_INCREMENT COMMENT 'Идентификатор статуса для типа документа',
  DocumentType_id       INT          NOT NULL COMMENT 'Тип документа (documenttypes.DocumentType_Id)',
  Parent_Status_Id      INT          NULL     COMMENT 'Родительский статус того же типа; NULL — корень (DRAFT)',
  DocumentStatus_Code   VARCHAR(30)  NULL     COMMENT 'Код базового статуса; NULL — небазовый статус',
  DocumentStatus_Name   VARCHAR(100) NOT NULL COMMENT 'Название статуса; пользователь может менять',
  DocumentStatus_Short  VARCHAR(20)  NULL     COMMENT 'Краткое название; пользователь может менять',
  DocumentStatus_Order  INT          NOT NULL COMMENT 'Порядок показа; уникален в пределах типа',
  PRIMARY KEY (DocumentStatus_Id),
  UNIQUE KEY uq_documentstatuses_type_code (DocumentType_id, DocumentStatus_Code),
  UNIQUE KEY uq_documentstatuses_type_order (DocumentType_id, DocumentStatus_Order),
  KEY fk_documentstatuses_base (DocumentStatus_Code),
  KEY ix_documentstatuses_parent (Parent_Status_Id),
  CONSTRAINT documentstatuses_documenttypes_FK FOREIGN KEY (DocumentType_id)
    REFERENCES hubtrade.documenttypes (DocumentType_Id) ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_documentstatuses_base FOREIGN KEY (DocumentStatus_Code)
    REFERENCES hubtrade.documentstatus_base (DocumentStatus_Code) ON UPDATE CASCADE,
  CONSTRAINT fk_documentstatuses_parent FOREIGN KEY (Parent_Status_Id)
    REFERENCES hubtrade.documentstatuses (DocumentStatus_Id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_general_ci
  COMMENT='Статусы типов документов: копируются в дочерний тип при его создании';

CREATE TABLE IF NOT EXISTS hubtrade.documentstatus_transitions (
  Transition_Id  INT NOT NULL AUTO_INCREMENT,
  FromStatus_Id  INT NOT NULL COMMENT 'Текущий статус',
  ToStatus_Id    INT NOT NULL COMMENT 'Статус, в который можно перейти',
  PRIMARY KEY (Transition_Id),
  UNIQUE KEY uq_transition (FromStatus_Id, ToStatus_Id),
  KEY ix_transition_to (ToStatus_Id),
  CONSTRAINT fk_transition_from FOREIGN KEY (FromStatus_Id)
    REFERENCES hubtrade.documentstatuses (DocumentStatus_Id) ON DELETE CASCADE,
  CONSTRAINT fk_transition_to FOREIGN KEY (ToStatus_Id)
    REFERENCES hubtrade.documentstatuses (DocumentStatus_Id) ON DELETE CASCADE,
  CONSTRAINT chk_transition_self CHECK (FromStatus_Id <> ToStatus_Id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3
  COMMENT='Разрешённые переходы статусов (оба статуса одного типа — проверяют процедуры)';
