CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Product__SetPath`(
  IN p_id INT)
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: пути товара по родителю (как SetParentsIds_goods_tree):
--   ParentIds    — Id от корня через запятую, включая сам товар;
--   ParentMCodes — краткие наименования от корня через '   /   ',
--                  с завершающим '   /  '.
-- Товар — лист каталога: у него нет вложенных записей.
-- Используется: Product_Create, Product_Update
-- ---------------------------------------------------------------------
  UPDATE global_db.rfr_goods_tree g
    JOIN global_db.rfr_goods_tree p ON p.MGoodGroupId = g.ParentId
     SET g.ParentIds    = CONCAT(IFNULL(NULLIF(p.ParentIds, ''), p.MGoodGroupId), ',', g.MGoodGroupId),
         g.ParentMCodes = CONCAT(IFNULL(p.ParentMCodes, ''), IF(IFNULL(p.ParentMCodes, '') = '', '', ' '), g.MCode, '   /  ')
   WHERE g.MGoodGroupId = p_id;
END
