-- =====================================================================
-- 68. Уровень прав «Выбор» (20) убран из локальных прав
-- ---------------------------------------------------------------------
-- Выполнять после 65. Остаются: Недоступен (0), Просмотр (10),
-- Редактирование (30). Если «Выбор» успели назначить роли, он станет
-- «Просмотром». Глобальные права (global_db) не меняются.
-- Скрипт можно выполнить повторно.
-- =====================================================================
SET NAMES utf8mb4;

START TRANSACTION;

UPDATE hubtrade.role_rights SET Right_Values_Value = 10 WHERE Right_Values_Value = 20;
DELETE FROM hubtrade.right_values WHERE Right_Values_Value = 20;

COMMIT;

-- ---------------------------------------------------------------------
-- Проверка
-- ---------------------------------------------------------------------
SELECT 'остался уровень «Выбор»' AS check_name, COUNT(*) AS must_be_0
  FROM hubtrade.right_values WHERE Right_Values_Value = 20
UNION ALL
SELECT 'прав ролей с этим уровнем', COUNT(*)
  FROM hubtrade.role_rights WHERE Right_Values_Value = 20
UNION ALL
SELECT 'уровней не хватает', 3 - COUNT(*)
  FROM hubtrade.right_values WHERE Right_Values_Value IN (0, 10, 30);
