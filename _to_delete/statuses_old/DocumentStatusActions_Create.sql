-- Действия при смене статуса документа (выполняет WhDoc_SetStatuses).
-- Правила для «Заявка на бронь» / «Ордер на бронь».

CREATE TABLE cwatis.documentstatus_actions (
  Action_Id          INT          NOT NULL AUTO_INCREMENT,
  DocumentType_Id    INT          NOT NULL COMMENT 'Тип документа, у которого меняется статус',
  Status_Code        VARCHAR(30)  NOT NULL COMMENT 'Код статуса (documentstatus_base)',
  Event              ENUM('SET','UNSET') NOT NULL COMMENT 'SET — статус отмечен, UNSET — отметка снята',
  Action             ENUM('CREATE_LINKED','SET_LINKED_STATUS','SET_BASIS_STATUS','DENY') NOT NULL
                     COMMENT 'CREATE_LINKED — создать документ Target_Type_Id (Request_Id = этот) в статусе Target_Status_Code; SET_LINKED_STATUS — перевести активные (не CANCELLED) документы Target_Type_Id с Request_Id = этот в Target_Status_Code; SET_BASIS_STATUS — перевести заявку-основание (Request_Id) в Target_Status_Code; DENY — запретить с сообщением Message',
  Target_Type_Id     INT          NULL     COMMENT 'Тип связанного документа (CREATE_LINKED, SET_LINKED_STATUS)',
  Target_Status_Code VARCHAR(30)  NULL     COMMENT 'Статус для связанного документа или основания',
  Number_Prefix      VARCHAR(20)  NULL     COMMENT 'CREATE_LINKED: номер = префикс + номер документа (нет номера — его Id)',
  Message            VARCHAR(100) NULL     COMMENT 'DENY: текст ошибки',
  Action_Order       INT          NOT NULL DEFAULT 10 COMMENT 'Порядок выполнения правил',
  Action_Comment     VARCHAR(255) NULL     COMMENT 'Пояснение',
  PRIMARY KEY (Action_Id),
  KEY ix_dsa_type_status (DocumentType_Id, Status_Code, Event),
  KEY ix_dsa_target_type (Target_Type_Id),
  KEY ix_dsa_status_code (Status_Code),
  KEY ix_dsa_target_code (Target_Status_Code),
  CONSTRAINT fk_dsa_type        FOREIGN KEY (DocumentType_Id)    REFERENCES cwatis.documenttypes (DocumentType_Id) ON DELETE CASCADE,
  CONSTRAINT fk_dsa_target_type FOREIGN KEY (Target_Type_Id)     REFERENCES cwatis.documenttypes (DocumentType_Id) ON DELETE CASCADE,
  CONSTRAINT fk_dsa_status      FOREIGN KEY (Status_Code)        REFERENCES cwatis.documentstatus_base (DocumentStatus_Code) ON UPDATE CASCADE,
  CONSTRAINT fk_dsa_target_code FOREIGN KEY (Target_Status_Code) REFERENCES cwatis.documentstatus_base (DocumentStatus_Code) ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3
  COMMENT='Действия при смене статуса документа (выполняет WhDoc_SetStatuses в своей транзакции)';

-- Правила «Заявка на бронь» (Request_Reserve) / «Ордер на бронь» (Order_Reserve)
INSERT INTO cwatis.documentstatus_actions
       (DocumentType_Id, Status_Code, Event, Action, Target_Type_Id, Target_Status_Code, Number_Prefix, Message, Action_Order, Action_Comment)
SELECT r.DocumentType_Id, x.status_code, x.event, x.action,
       IF(x.target = 'O', o.DocumentType_Id, NULL), x.target_code, x.prefix, x.message, x.ord, x.cmt
  FROM cwatis.documenttypes r
  JOIN cwatis.documenttypes o ON o.DocumentType_Code = 'Order_Reserve'
  JOIN (
        SELECT 'R' AS src, 'CONFIRMED' AS status_code, 'SET'   AS event, 'CREATE_LINKED'     AS action, 'O' AS target, 'CONFIRMED' AS target_code, 'O_' AS prefix, NULL AS message, 10 AS ord, 'Заявка подтверждена — создаётся ордер на бронь в том же статусе' AS cmt
        UNION ALL SELECT 'R', 'CONFIRMED', 'UNSET', 'SET_LINKED_STATUS', 'O', 'CANCELLED', NULL, NULL, 20, 'Заявка возвращена в черновик — ордер отменяется'
        UNION ALL SELECT 'R', 'REJECTED',  'SET',   'SET_LINKED_STATUS', 'O', 'CANCELLED', NULL, NULL, 30, 'Заявка отклонена — ордер отменяется'
        UNION ALL SELECT 'R', 'CANCELLED', 'SET',   'SET_LINKED_STATUS', 'O', 'CANCELLED', NULL, NULL, 40, 'Заявка прервана — ордер отменяется'
       ) x ON TRUE
 WHERE r.DocumentType_Code = 'Request_Reserve' AND x.src = 'R'
UNION ALL
SELECT o.DocumentType_Id, x.status_code, x.event, x.action, NULL, x.target_code, NULL, x.message, x.ord, x.cmt
  FROM cwatis.documenttypes o
  JOIN (
        SELECT 'EXECUTED' AS status_code, 'SET' AS event, 'SET_BASIS_STATUS' AS action, 'EXECUTED' AS target_code, NULL AS message, 10 AS ord, 'Бронь исполнена — заявка исполнена' AS cmt
        UNION ALL SELECT 'CANCELLED', 'SET',   'SET_BASIS_STATUS', 'CANCELLED', NULL, 20, 'Ордер отменён — заявка прервана'
        UNION ALL SELECT 'EXECUTED',  'UNSET', 'DENY',             NULL, 'Откат брони запрещён', 30, 'Откат исполненной брони пока запрещён'
       ) x ON TRUE
 WHERE o.DocumentType_Code = 'Order_Reserve';
