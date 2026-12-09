-- =====================================================================
-- Статусы документов: справочник статусов, привязанных к типу документа.
-- Структура совпадает с таблицей на сервере (cwatis.documentstatuses).
--   * Код статуса уникален в пределах типа (DRAFT, PENDING, APPROVED, ...).
--   * Статусы наследуются по дереву типов: новый или перенесённый тип получает
--     статусы родителя (DocStatus__InheritSubtree); у потомка их можно только
--     дополнять. Код не меняется, наименование может отличаться на каждом уровне.
--   * Статусы удаляются вместе с типом документа (ON DELETE CASCADE);
--     ссылки из документов на статус должны быть внешним ключом ON DELETE RESTRICT.
-- Используется: DocumentStatusRepository, процедуры DocStatus_*
-- =====================================================================
CREATE TABLE IF NOT EXISTS cwatis.documentstatuses (
  DocumentStatus_Id     INT          NOT NULL AUTO_INCREMENT COMMENT 'Идентификатор статуса для типа документа',
  DocumentType_id       INT          NOT NULL COMMENT 'Тип документа (documenttypes.DocumentType_Id)',
  DocumentStatus_Code   VARCHAR(30)  NOT NULL COMMENT 'Системный код статуса (DRAFT, PENDING, APPROVED, ...); не меняется',
  DocumentStatus_Name   VARCHAR(100) NOT NULL COMMENT 'Название статуса; пользователь может менять',
  DocumentStatus_Short  VARCHAR(20)  NULL     COMMENT 'Краткое название; пользователь может менять',
  DocumentStatus_Order  INT          NOT NULL COMMENT 'Порядок показа статусов; на логику не влияет',
  PRIMARY KEY (DocumentStatus_Id),
  UNIQUE KEY uq_documentstatuses_type_code (DocumentType_id, DocumentStatus_Code),
  CONSTRAINT documentstatuses_documenttypes_FK FOREIGN KEY (DocumentType_id)
    REFERENCES cwatis.documenttypes (DocumentType_Id) ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_general_ci
  COMMENT='Статусы документов: наследуются по дереву типов, у потомка только дополняются';
