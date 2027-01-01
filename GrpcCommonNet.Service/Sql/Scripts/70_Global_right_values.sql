-- =====================================================================
-- 70. Уровень прав «Выбор» (20) убран из глобальных прав
-- ---------------------------------------------------------------------
-- Меняются данные global_db.role_rights и global_db.right_values.
-- «Выбор» у ролей становится «Просмотром» (10), затем уровень удаляется.
-- ВНИМАНИЕ: просто удалить уровень нельзя — внешний ключ role_rights с
-- каскадным удалением сотрёт вместе с ним и сами права ролей.
-- global_db общая: права меняются и в других программах, которые её читают.
-- Скрипт можно выполнить повторно.
--
-- Вернуть как было (на 31.12.2026 «Выбор» стоял в 17 правах двух ролей):
--   INSERT INTO global_db.right_values (Right_Values_Value, Right_Values_ValueDisplayName) VALUES (20, 'Выбор');
--   UPDATE global_db.role_rights r
--     JOIN global_db.right_objects o ON o.Right_Object_Id = r.Right_Object_Id
--      SET r.Right_Values_Value = 20
--    WHERE (r.Role_Id = 56 AND o.Right_Object_Code IN ('DSSGroup', 'AddEditDSS', 'DeleteDSS', 'CurrenciesGroup',
--             'CurrencyRates', 'Currencies', 'GeoGroup', 'Cities', 'Places', 'Countries', 'Departments', 'Owners',
--             'GoodsGroup', 'Units', 'CatalogGoods', 'CatalogHScodes'))
--       OR (r.Role_Id = 59 AND o.Right_Object_Code = 'CurrenciesGroup');
-- =====================================================================
SET NAMES utf8mb4;

START TRANSACTION;

UPDATE global_db.role_rights SET Right_Values_Value = 10 WHERE Right_Values_Value = 20;
DELETE FROM global_db.right_values WHERE Right_Values_Value = 20;

COMMIT;

-- ---------------------------------------------------------------------
-- Проверка
-- ---------------------------------------------------------------------
SELECT 'остался уровень «Выбор»' AS check_name, COUNT(*) AS must_be_0
  FROM global_db.right_values WHERE Right_Values_Value = 20
UNION ALL
SELECT 'прав ролей с этим уровнем', COUNT(*)
  FROM global_db.role_rights WHERE Right_Values_Value = 20
UNION ALL
SELECT 'уровней не хватает', 3 - COUNT(*)
  FROM global_db.right_values WHERE Right_Values_Value IN (0, 10, 30);

-- Для сведения: всего прав ролей (до скрипта было 129)
SELECT COUNT(*) AS role_rights_total FROM global_db.role_rights;
