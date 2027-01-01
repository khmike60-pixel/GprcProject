CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhStock_Transfer`(
  IN p_date    DATE,             -- день, на конец которого подтверждаются остатки
  IN p_user_id INT,
  IN p_user_by VARCHAR(50))
    MODIFIES SQL DATA
begin
-- =====================================================================
-- Перенос остатков: подтверждённые остатки (wh_balance_register) всех
-- складов и мест — на конец дня p_date (23:59:59).
--   * Остаток рассчитывается от прежнего подтверждённого, вперёд или назад
--     (WhStock__NodeQty). Записываются и нулевые.
--   * Прежние записи реестра удаляются, операции остаются.
--   * Записи нет у товара, которого до этой даты в месте не было. Если он
--     появится задним числом, нулевую запись добавит WhDoc__Post.
--   * Сумма (BalanceReg_Sum) не переносится: правила сумм ещё не заданы.
--   * Бронь не переносится: она считается по статусам документов.
--   * День — только прошедший: операции текущего ещё не закончены.
--   * Одна транзакция; проведение документов на это время ждёт. Второй
--     одновременный перенос — ошибка.
-- Результат: Confirmed_At, Previous_At (NULL — не было), Row_Count,
--   Negative_Count (отрицательных).
-- Зависит от: WhStock__NodeQty
-- Используется: WhDocumentRepository.TransferStockAsync
-- =====================================================================
  DECLARE v_dt    DATETIME DEFAULT CAST(CONCAT(p_date, ' 23:59:59') AS DATETIME);
  DECLARE v_old   DATETIME DEFAULT NULL;
  DECLARE v_dummy BIGINT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    DO RELEASE_LOCK('hubtrade.WhStock_Transfer');
    RESIGNAL;
  END;

  IF p_date IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указана дата переноса остатков';
  END IF;
  IF v_dt >= NOW() THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Перенести остатки можно только на прошедший день';
  END IF;
  IF IFNULL(GET_LOCK('hubtrade.WhStock_Transfer', 0), 0) <> 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Остатки уже переносит другой пользователь';
  END IF;

  START TRANSACTION;
  -- сначала реестр, затем операции — в том же порядке, что и WhDoc__Post;
  -- операции не меняются, пока считаются остатки
  SELECT MAX(b.BalanceReg_DateTime) INTO v_old FROM hubtrade.wh_balance_register b FOR UPDATE;
  SELECT COUNT(o.Operation_Qty) INTO v_dummy FROM hubtrade.wh_operations o FOR SHARE;

  DROP TEMPORARY TABLE IF EXISTS tmp_wh_transfer;
  CREATE TEMPORARY TABLE tmp_wh_transfer (
    Location_Id  INT NOT NULL,
    MGoodGroupId INT NOT NULL,
    Qty          DECIMAL(20,2) NOT NULL,
    PRIMARY KEY (Location_Id, MGoodGroupId));
  INSERT INTO tmp_wh_transfer (Location_Id, MGoodGroupId, Qty)
  SELECT k.Location_Id, k.MGoodGroupId, hubtrade.WhStock__NodeQty(k.Location_Id, k.MGoodGroupId, v_dt)
    FROM (SELECT o.Location_Id, o.MGoodGroupId
            FROM hubtrade.wh_operations o
           WHERE o.Operation_Qty <> 0 AND o.Operation_DateTime <= v_dt
           UNION
          SELECT b.Location_Id, b.MGoodGroupId FROM hubtrade.wh_balance_register b) k;

  DELETE FROM hubtrade.wh_balance_register;
  INSERT INTO hubtrade.wh_balance_register
         (Location_Id, MGoodGroupId, BalanceReg_DateTime, BalanceReg_Qty, BalanceReg_Comment, create_at, create_by, create_userid)
  SELECT t.Location_Id, t.MGoodGroupId, v_dt, t.Qty,
         IF(v_old IS NULL, 'Перенос остатков', CONCAT('Перенос остатков с ', DATE_FORMAT(v_old, '%d.%m.%Y'))),
         NOW(), p_user_by, NULLIF(p_user_id, 0)
    FROM tmp_wh_transfer t;
  COMMIT;
  DO RELEASE_LOCK('hubtrade.WhStock_Transfer');

  SELECT v_dt AS Confirmed_At, v_old AS Previous_At, COUNT(*) AS Row_Count, IFNULL(SUM(t.Qty < 0), 0) AS Negative_Count
    FROM tmp_wh_transfer t;
  DROP TEMPORARY TABLE IF EXISTS tmp_wh_transfer;
END