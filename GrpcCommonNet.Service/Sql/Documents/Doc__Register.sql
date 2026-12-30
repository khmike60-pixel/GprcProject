CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Doc__Register`(
  IN  p_type_id     INT,
  IN  p_kind        VARCHAR(20),     -- ожидаемый вид документа (WH, CONTRACT ...)
  IN  p_number      VARCHAR(255),
  IN  p_date        DATE,
  IN  p_contract_id INT,
  IN  p_basis_id    INT,
  IN  p_from_id     INT,
  IN  p_to_id       INT,
  IN  p_loc_from_id INT,
  IN  p_loc_to_id   INT,
  IN  p_currency_id INT,
  IN  p_status_id   INT,             -- NULL/0 — базовый DRAFT типа
  IN  p_status_date DATETIME,        -- NULL — сейчас; у черновика — всегда дата документа
  IN  p_is_system   TINYINT,         -- 1 — документ создаёт система
  IN  p_user_id     INT,
  IN  p_user_by     VARCHAR(50),
  OUT p_doc_id      INT)
begin
-- ---------------------------------------------------------------------
-- Служебная: создание строки реестра и первой строки истории.
--   * Тип: существует, не представление, вид = p_kind, указана форма
--     (DocumentType_Form) — иначе документы типа не создаются.
--   * Статус: статус этого типа; NULL — базовый DRAFT.
--   * Дата статуса категории DRAFT = дате документа.
--   * Ссылки — Doc__CheckLinks. 0 в ссылках считается NULL.
--   * Своей транзакции нет.
-- Используется: WhDoc_Create, WhDoc__CreateTransferIn, Contract_Create
-- ---------------------------------------------------------------------
  DECLARE v_kind   VARCHAR(20);
  DECLARE v_base   INT;
  DECLARE v_form   VARCHAR(255);
  DECLARE v_found  INT DEFAULT 0;
  DECLARE v_status INT DEFAULT NULLIF(p_status_id, 0);
  DECLARE v_date   DATETIME DEFAULT IFNULL(p_status_date, NOW());

  SELECT 1, t.Doc_Kind, t.Base_Type_Id, t.DocumentType_Form INTO v_found, v_kind, v_base, v_form
    FROM hubtrade.documenttypes t WHERE t.DocumentType_Id = p_type_id;
  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Тип документа не найден';
  END IF;
  IF v_base IS NOT NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ создаётся в основном типе, а не в представлении';
  END IF;
  IF NOT (v_kind <=> p_kind) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Вид типа документа не подходит для этого документа';
  END IF;
  IF IFNULL(TRIM(v_form), '') = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'У типа не указана форма: документы этого типа не создаются';
  END IF;
  IF p_date IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указана дата документа';
  END IF;

  IF v_status IS NULL THEN
    SET v_status = hubtrade.Doc__BaseStatusId(p_type_id, 'DRAFT');
  ELSEIF NOT EXISTS (SELECT 1 FROM hubtrade.documentstatuses s
                      WHERE s.DocumentStatus_Id = v_status AND s.DocumentType_id = p_type_id) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Статус не относится к типу документа';
  END IF;
  IF v_status IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'У типа документа нет базового статуса DRAFT';
  END IF;

  IF EXISTS (SELECT 1 FROM hubtrade.documentstatuses s
              WHERE s.DocumentStatus_Id = v_status AND s.DocumentStatus_Code = 'DRAFT') THEN
    SET v_date = p_date;
  END IF;

  CALL hubtrade.Doc__CheckLinks(NULL, NULLIF(p_contract_id, 0), NULLIF(p_basis_id, 0));

  INSERT INTO hubtrade.doc_registry
         (DocumentType_Id, Doc_Number, Doc_Date, Contract_Id, Basis_Id,
          ContragentFrom_Id, ContragentTo_Id, LocationFrom_Id, LocationTo_Id, CurrencyId,
          DocumentStatus_Id, Status_Date, create_at, create_by, create_userid)
  VALUES (p_type_id, NULLIF(TRIM(p_number), ''), p_date, NULLIF(p_contract_id, 0), NULLIF(p_basis_id, 0),
          NULLIF(p_from_id, 0), NULLIF(p_to_id, 0), NULLIF(p_loc_from_id, 0), NULLIF(p_loc_to_id, 0), NULLIF(p_currency_id, 0),
          v_status, v_date, NOW(), p_user_by, NULLIF(p_user_id, 0));
  SET p_doc_id = LAST_INSERT_ID();

  INSERT INTO hubtrade.document_status_history
         (Doc_Id, View_Type_Id, From_Status_Id, To_Status_Id, Status_Date, Is_System, create_at, create_by, create_userid)
  VALUES (p_doc_id, p_type_id, NULL, v_status, v_date, IFNULL(p_is_system, 0), NOW(), p_user_by, NULLIF(p_user_id, 0));
END