CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Doc_GetStatus`(
  IN p_doc_id  INT,
  IN p_view_id INT)
begin
-- ---------------------------------------------------------------------
-- Статус документа для формы статусов в представлении p_view_id
-- (0/NULL — тип документа). Названия статусов — в представлении.
-- Четыре результата:
--   1. Документ: Doc_Id, View_Type_Id, DocumentStatus_Id, Status_Code
--      (категория), Status_Name, Status_Short, Status_Date.
--   2. История по порядку: из статуса / в статус (Id, категория, название),
--      дата, причина, системный, представление, кто и когда.
--   3. Переходы пользователя из текущего статуса в этом представлении
--      (системные не показываются).
--   4. Статусы для формы: статусы из переходов этого представления и его
--      представлений-ордеров и текущий статус; по порядку.
--      Is_Final = 1 — из статуса нет переходов ни в одном представлении
--      документа (тип и его ордера).
-- Используется: WhDocumentRepository.GetStatusAsync, ContractRepository.GetStatusAsync
-- ---------------------------------------------------------------------
  DECLARE v_type INT;
  DECLARE v_view INT;
  DECLARE v_cur  INT;
  DECLARE v_base INT;

  SELECT r.DocumentType_Id, r.DocumentStatus_Id INTO v_type, v_cur
    FROM hubtrade.doc_registry r WHERE r.Doc_Id = p_doc_id;
  IF v_type IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;
  SET v_view = IFNULL(NULLIF(p_view_id, 0), v_type);
  IF v_view <> v_type THEN
    SELECT t.Base_Type_Id INTO v_base FROM hubtrade.documenttypes t WHERE t.DocumentType_Id = v_view;
    IF NOT (v_base <=> v_type) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Представление не относится к типу документа';
    END IF;
  END IF;

  SELECT r.Doc_Id, v_view AS View_Type_Id, r.DocumentStatus_Id, s.DocumentStatus_Code AS Status_Code,
         hubtrade.Doc__StatusName(v_view, r.DocumentStatus_Id) AS Status_Name,
         hubtrade.Doc__StatusShort(v_view, r.DocumentStatus_Id) AS Status_Short,
         r.Status_Date
    FROM hubtrade.doc_registry r
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
   WHERE r.Doc_Id = p_doc_id;

  SELECT h.History_Id,
         h.From_Status_Id, sf.DocumentStatus_Code AS From_Code, hubtrade.Doc__StatusName(v_view, h.From_Status_Id) AS From_Name,
         h.To_Status_Id, st.DocumentStatus_Code AS To_Code, hubtrade.Doc__StatusName(v_view, h.To_Status_Id) AS To_Name,
         h.Status_Date, h.Reason, h.Is_System, h.View_Type_Id, h.create_at, h.create_by, h.create_userid
    FROM hubtrade.document_status_history h
    LEFT JOIN hubtrade.documentstatuses sf ON sf.DocumentStatus_Id = h.From_Status_Id
    JOIN hubtrade.documentstatuses st ON st.DocumentStatus_Id = h.To_Status_Id
   WHERE h.Doc_Id = p_doc_id
   ORDER BY h.History_Id;

  SELECT x.ToStatus_Id AS To_Status_Id, s.DocumentStatus_Code AS To_Code,
         hubtrade.Doc__StatusName(v_view, x.ToStatus_Id) AS To_Name, s.DocumentStatus_Order
    FROM hubtrade.documentstatus_transitions x
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = x.ToStatus_Id
   WHERE x.View_Type_Id = v_view
     AND x.FromStatus_Id = v_cur
     AND x.Is_System = 0
   ORDER BY s.DocumentStatus_Order;

  SELECT s.DocumentStatus_Id, s.DocumentStatus_Code AS Status_Code,
         hubtrade.Doc__StatusName(v_view, s.DocumentStatus_Id) AS Status_Name,
         hubtrade.Doc__StatusShort(v_view, s.DocumentStatus_Id) AS Status_Short,
         s.DocumentStatus_Order,
         NOT EXISTS (SELECT 1 FROM hubtrade.documentstatus_transitions f
                      WHERE f.FromStatus_Id = s.DocumentStatus_Id
                        AND (f.View_Type_Id = v_type
                             OR f.View_Type_Id IN (SELECT o.DocumentType_Id FROM hubtrade.documenttypes o
                                                    WHERE o.Base_Type_Id = v_type))) AS Is_Final
    FROM hubtrade.documentstatuses s
   WHERE s.DocumentType_id = v_type
     AND (s.DocumentStatus_Id = v_cur
          OR EXISTS (SELECT 1 FROM hubtrade.documentstatus_transitions x
                      WHERE (x.View_Type_Id = v_view
                             OR x.View_Type_Id IN (SELECT o.DocumentType_Id FROM hubtrade.documenttypes o
                                                    WHERE o.Base_Type_Id = v_view))
                        AND (x.FromStatus_Id = s.DocumentStatus_Id OR x.ToStatus_Id = s.DocumentStatus_Id)))
   ORDER BY s.DocumentStatus_Order;
END