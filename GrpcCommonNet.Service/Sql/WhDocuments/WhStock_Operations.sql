CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhStock_Operations`(
  IN p_location_id   INT,        -- склад или место с вложенными; 0/NULL — все склады
  IN p_good_id       INT,
  IN p_from          DATETIME,   -- начало периода (включительно); NULL — с начала учёта
  IN p_to            DATETIME,   -- конец периода (включительно); NULL или позже текущего — сейчас
  IN p_warehouse_ids TEXT)       -- только эти склады (Id через запятую; '' — ни одного); NULL — без ограничения
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Из чего сложилась строка формы остатков: операции и брони одного товара.
-- Результат 1 — операции за период, по дате: Operation_Id, Operation_DateTime,
--   Qty (приход +, расход −), место, документ, контрагент, кто провёл.
--   Перемещение внутри выбранного склада не показывается: в обороты оно не
--   входит (WhStock_Turnover). Чтобы увидеть его, выбирают место.
-- Результат 2 — документы, которые занимали товар в этот период (брони и
--   непринятые отгрузки на другой склад): Qty, Date_From, Date_To (NULL — не
--   закончилась), Is_Begin и Is_End — занимал на начало и на конец периода.
--   У места хранения пусто: бронь ведётся по складу.
-- Использует: WhDoc__ReservePeriod
-- Используется: WhDocumentRepository.ListStockOperationsAsync
-- ---------------------------------------------------------------------
  DECLARE v_location INT DEFAULT NULLIF(p_location_id, 0);
  DECLARE v_to       DATETIME DEFAULT LEAST(IFNULL(p_to, NOW()), NOW());
  DECLARE v_begin    DATETIME DEFAULT p_from - INTERVAL 1 SECOND;       -- момент остатка на начало
  DECLARE v_loc_type INT;

  SET v_loc_type = (SELECT l.location_type FROM global_db.locations l WHERE l.location_id = v_location);

  WITH ops AS (
    SELECT o.Operation_Id, o.Doc_Id, o.Operation_DateTime, o.Operation_Qty, o.create_by,
           loc.location_name, global_db.Location__WarehouseId(loc.location_ids) AS Warehouse_Id, loc.location_type
      FROM hubtrade.wh_operations o
      JOIN global_db.locations loc ON loc.location_id = o.Location_Id
     WHERE o.MGoodGroupId = p_good_id
       AND o.Operation_Qty <> 0
       AND o.Operation_DateTime <= v_to
       AND (p_from IS NULL OR o.Operation_DateTime >= p_from)
       AND (v_location IS NULL OR FIND_IN_SET(v_location, loc.location_ids) > 0)
       AND (p_warehouse_ids IS NULL OR FIND_IN_SET(global_db.Location__WarehouseId(loc.location_ids), p_warehouse_ids) > 0)
  )
  SELECT o.Operation_Id, o.Operation_DateTime, o.Operation_Qty AS Qty, o.create_by AS User_By,
         w.location_name AS Warehouse_Name, IF(o.location_type = 3, o.location_name, NULL) AS Place_Name,
         o.Doc_Id,
         r.Doc_Number, v.DocumentType_Id, v.DocumentType_Code, v.DocumentType_Name, v.DocumentType_Form,
         s.DocumentStatus_Name,
         IF(o.Operation_Qty > 0, cf.MCODE_SUBJ, ct.MCODE_SUBJ) AS Contragent_Name
    FROM ops o
    JOIN hubtrade.doc_registry r ON r.Doc_Id = o.Doc_Id
    JOIN hubtrade.documenttypes v ON v.DocumentType_Id = r.DocumentType_Id
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
    LEFT JOIN global_db.locations w ON w.location_id = o.Warehouse_Id
    LEFT JOIN global_db.m_subject cf ON cf.ID_M_SUBJ = r.ContragentFrom_Id
    LEFT JOIN global_db.m_subject ct ON ct.ID_M_SUBJ = r.ContragentTo_Id
   WHERE o.Doc_Id NOT IN (SELECT z.Doc_Id FROM (SELECT x.Doc_Id FROM ops x GROUP BY x.Doc_Id HAVING SUM(x.Operation_Qty) = 0) z)
   ORDER BY o.Operation_DateTime, o.Operation_Id;

  SELECT b.Doc_Id, b.Qty, b.Date_From, b.Date_To,
         IFNULL(b.Date_From <= v_begin AND (b.Date_To IS NULL OR b.Date_To > v_begin), 0) AS Is_Begin,
         (b.Date_From <= v_to AND (b.Date_To IS NULL OR b.Date_To > v_to))                AS Is_End,
         w.location_name AS Warehouse_Name,
         r.Doc_Number, v.DocumentType_Id, v.DocumentType_Code, v.DocumentType_Name, v.DocumentType_Form,
         s.DocumentStatus_Name,
         ct.MCODE_SUBJ AS Contragent_Name, r.create_by AS User_By
    FROM (SELECT p.Doc_Id, p.Qty, CAST(SUBSTRING_INDEX(p.Period, ',', 1) AS DATETIME) AS Date_From,
                 IF(CHAR_LENGTH(p.Period) < 39, NULL, CAST(SUBSTRING_INDEX(p.Period, ',', -1) AS DATETIME)) AS Date_To
            FROM (SELECT d.Doc_Id, d.Qty, hubtrade.WhDoc__ReservePeriod(d.Doc_Id) AS Period
                    FROM (SELECT l.WhDocument_Id AS Doc_Id, SUM(l.WhDocLine_Qty) AS Qty
                            FROM hubtrade.wh_document_lines l
                            JOIN hubtrade.doc_registry rr ON rr.Doc_Id = l.WhDocument_Id
                            JOIN global_db.locations loc ON loc.location_id = rr.LocationFrom_Id
                           WHERE l.MGoodGroupId = p_good_id
                             AND IFNULL(v_loc_type, 0) < 3
                             AND (v_location IS NULL OR FIND_IN_SET(v_location, loc.location_ids) > 0)
                             AND (p_warehouse_ids IS NULL OR FIND_IN_SET(global_db.Location__WarehouseId(loc.location_ids), p_warehouse_ids) > 0)
                           GROUP BY l.WhDocument_Id
                          HAVING SUM(l.WhDocLine_Qty) <> 0) d) p
           WHERE p.Period IS NOT NULL) b
    JOIN hubtrade.doc_registry r ON r.Doc_Id = b.Doc_Id
    JOIN hubtrade.documenttypes v ON v.DocumentType_Id = r.DocumentType_Id
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
    LEFT JOIN global_db.locations w ON w.location_id = r.LocationFrom_Id
    LEFT JOIN global_db.m_subject ct ON ct.ID_M_SUBJ = r.ContragentTo_Id
   WHERE b.Date_From <= v_to
     AND (b.Date_To IS NULL OR v_begin IS NULL OR b.Date_To > v_begin)
   ORDER BY b.Date_From, b.Doc_Id;
END