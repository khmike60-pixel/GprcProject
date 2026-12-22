-- 41. Форма статусов: признак окончательного статуса.
--     WhDoc_GetStatus, четвёртый результат: столбец Is_Final — из статуса нет
--     переходов ни в одном представлении документа. Клиент перед переходом в такой
--     статус спрашивает подтверждение. Данные и триггеры не меняются.

DROP PROCEDURE IF EXISTS cwatis.WhDoc_GetStatus;

DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDoc_GetStatus`(
  IN p_id      INT,
  IN p_view_id INT)
begin
-- ---------------------------------------------------------------------
-- Статус складского документа для формы статусов, в представлении
-- p_view_id (0/NULL — тип документа). Четыре результата:
--   1. Документ: текущий статус (код, наименование в представлении,
--      краткое, дата).
--   2. История: переходы по порядку (наименования — в представлении).
--   3. Переходы пользователя из текущего статуса в этом представлении
--      (системные не показываются).
--   4. Статусы представления для формы: те, что есть в его переходах
--      (ручных и системных) и в переходах его ордер-представлений (у заявки
--      видны «Исполнен» и «Отклонен», которые ставит кладовщик в ордере),
--      и текущий статус документа; по порядку.
--      Is_Final = 1 — окончательный статус: из него нет переходов ни в одном
--      представлении документа (тип документа и его ордера), ни ручных, ни системных.
-- Используется: WhDocumentRepository.GetStatusAsync
-- ---------------------------------------------------------------------
  DECLARE v_type_id INT;
  DECLARE v_view_id INT;
  DECLARE v_code    VARCHAR(30);

  SELECT d.DocumentType_Id, d.Status_Code INTO v_type_id, v_code
    FROM cwatis.wh_documents d WHERE d.WhDocument_Id = p_id;
  IF v_type_id IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;
  SET v_view_id = IFNULL(NULLIF(p_view_id, 0), v_type_id);

  SELECT d.WhDocument_Id, v_view_id AS View_Type_Id, d.Status_Code, d.Status_Date,
         IFNULL(n.Status_Name, b.DocumentStatus_Name) AS Status_Name, b.DocumentStatus_Short AS Status_Short
    FROM cwatis.wh_documents d
    JOIN cwatis.documentstatus_base b ON b.DocumentStatus_Code = d.Status_Code
    LEFT JOIN cwatis.documenttype_status_names n ON n.DocumentType_Id = v_view_id AND n.Status_Code = d.Status_Code
   WHERE d.WhDocument_Id = p_id;

  SELECT h.History_Id, h.From_Code, IFNULL(nf.Status_Name, bf.DocumentStatus_Name) AS From_Name,
         h.To_Code, IFNULL(nt.Status_Name, bt.DocumentStatus_Name) AS To_Name,
         h.Status_Date, h.Reason, h.Is_System, h.create_at, h.create_by, h.create_userid
    FROM cwatis.whdocument_status_history h
    LEFT JOIN cwatis.documentstatus_base bf ON bf.DocumentStatus_Code = h.From_Code
    LEFT JOIN cwatis.documenttype_status_names nf ON nf.DocumentType_Id = v_view_id AND nf.Status_Code = h.From_Code
    JOIN cwatis.documentstatus_base bt ON bt.DocumentStatus_Code = h.To_Code
    LEFT JOIN cwatis.documenttype_status_names nt ON nt.DocumentType_Id = v_view_id AND nt.Status_Code = h.To_Code
   WHERE h.WhDocument_Id = p_id
   ORDER BY h.History_Id;

  SELECT x.To_Code, IFNULL(n.Status_Name, b.DocumentStatus_Name) AS To_Name, b.DocumentStatus_Order
    FROM cwatis.documenttype_transitions x
    JOIN cwatis.documentstatus_base b ON b.DocumentStatus_Code = x.To_Code
    LEFT JOIN cwatis.documenttype_status_names n ON n.DocumentType_Id = v_view_id AND n.Status_Code = x.To_Code
   WHERE x.DocumentType_Id = v_view_id
     AND x.From_Code = v_code
     AND x.Is_System = 0
   ORDER BY b.DocumentStatus_Order;

  SELECT b.DocumentStatus_Code AS Status_Code,
         IFNULL(n.Status_Name, b.DocumentStatus_Name) AS Status_Name,
         b.DocumentStatus_Short AS Status_Short, b.DocumentStatus_Order,
         NOT EXISTS (SELECT 1 FROM cwatis.documenttype_transitions f
                      WHERE f.From_Code = b.DocumentStatus_Code
                        AND (f.DocumentType_Id = v_type_id
                             OR f.DocumentType_Id IN (SELECT o.DocumentType_Id FROM cwatis.documenttypes o
                                                       WHERE o.Base_Type_Id = v_type_id))) AS Is_Final
    FROM cwatis.documentstatus_base b
    LEFT JOIN cwatis.documenttype_status_names n ON n.DocumentType_Id = v_view_id AND n.Status_Code = b.DocumentStatus_Code
   WHERE b.DocumentStatus_Code = v_code
      OR EXISTS (SELECT 1 FROM cwatis.documenttype_transitions x
                  WHERE (x.DocumentType_Id = v_view_id
                         OR x.DocumentType_Id IN (SELECT o.DocumentType_Id FROM cwatis.documenttypes o
                                                   WHERE o.Base_Type_Id = v_view_id))
                    AND (x.From_Code = b.DocumentStatus_Code OR x.To_Code = b.DocumentStatus_Code))
   ORDER BY b.DocumentStatus_Order;
END$$
DELIMITER ;
