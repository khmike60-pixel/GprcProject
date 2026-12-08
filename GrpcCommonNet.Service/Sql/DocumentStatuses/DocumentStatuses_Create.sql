-- =====================================================================
-- Статусы документов: справочник статусов, привязанных к типу документа.
-- Выполнить один раз на БД cwatis (если таблица уже есть с другими именами —
-- привести DocumentStatusRepository к её структуре).
--   * Код статуса уникален в пределах типа (DRAFT, PENDING, APPROVED, ...).
--   * Статусы удаляются вместе с типом документа (ON DELETE CASCADE);
--     ссылки из документов на статус должны быть внешним ключом ON DELETE RESTRICT.
-- Используется: DocumentStatusRepository
-- =====================================================================
CREATE TABLE IF NOT EXISTS cwatis.documentstatuses (
  DocumentStatus_Id     INT          NOT NULL AUTO_INCREMENT,
  DocumentType_Id       INT          NOT NULL,
  DocumentStatus_Name   VARCHAR(250) NOT NULL,
  DocumentStatus_Short  VARCHAR(50)  NULL,
  DocumentStatus_Order  INT          NOT NULL DEFAULT 0,
  DocumentStatus_Code   VARCHAR(50)  NOT NULL,
  PRIMARY KEY (DocumentStatus_Id),
  UNIQUE KEY uq_documentstatuses_type_code (DocumentType_Id, DocumentStatus_Code),
  KEY ix_documentstatuses_type_order (DocumentType_Id, DocumentStatus_Order),
  CONSTRAINT fk_documentstatuses_type FOREIGN KEY (DocumentType_Id)
    REFERENCES cwatis.documenttypes (DocumentType_Id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
