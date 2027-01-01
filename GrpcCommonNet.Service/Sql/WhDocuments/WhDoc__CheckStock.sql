CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDoc__CheckStock`(
  IN p_doc_id INT,
  IN p_date   DATETIME,     -- дата проведения
  IN p_posted TINYINT)      -- 1 — операции документа уже записаны
begin
-- ---------------------------------------------------------------------
-- Служебная: хватает ли наличия на складе-отправителе. Нехватка — ошибка.
--   Проверяются два момента — дата проведения и сейчас: при проведении
--   задним числом товар мог уйти позже.
--   Дата проведения не позже подтверждённых остатков (WhStock__ConfirmedAt) —
--     не проверяется: текущие остатки такой документ не меняет.
--   Место отбора здесь не проверяется (предупреждает WhDoc_CheckExecute).
-- Используется: WhDoc__Post, WhDoc__OnStatus (отгрузка на другой склад)
-- ---------------------------------------------------------------------
  DECLARE v_warehouse INT;
  DECLARE v_confirmed TINYINT DEFAULT IFNULL(p_date <= hubtrade.WhStock__ConfirmedAt(), 0);
  DECLARE v_msg       VARCHAR(500);

  SELECT r.LocationFrom_Id INTO v_warehouse FROM hubtrade.doc_registry r WHERE r.Doc_Id = p_doc_id;
  IF v_warehouse IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указан склад отправителя: провести документ нельзя';
  END IF;
  -- одновременное проведение по одному складу — по очереди
  SELECT l.location_id INTO v_warehouse FROM global_db.locations l WHERE l.location_id = v_warehouse FOR UPDATE;

  SET v_msg = (
    SELECT CONCAT('Не хватает товара «', LEFT(IFNULL(g.MCode, g.MGoodGroupId), 40), '»: нужно ',
                  CAST(x.Need AS CHAR), ', есть ', CAST(x.Available AS CHAR))
      FROM (SELECT n.MGoodGroupId, n.Need,
                   LEAST(hubtrade.WhStock__Qty(v_warehouse, n.MGoodGroupId, p_date),
                         hubtrade.WhStock__Qty(v_warehouse, n.MGoodGroupId, NOW()))
                   + IF(p_posted = 1, n.Need, 0) AS Available
              FROM (SELECT l.MGoodGroupId, SUM(l.WhDocLine_Qty) AS Need
                      FROM hubtrade.wh_document_lines l
                     WHERE l.WhDocument_Id = p_doc_id
                       AND v_confirmed = 0
                     GROUP BY l.MGoodGroupId) n) x
      JOIN global_db.rfr_goods_tree g ON g.MGoodGroupId = x.MGoodGroupId
     WHERE x.Available < x.Need
       AND IFNULL(g.IsService, 0) = 0
     ORDER BY g.MCode
     LIMIT 1);
  IF v_msg IS NOT NULL THEN
    SET v_msg = LEFT(v_msg, 128);
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;
END