CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`WhDoc__BaseCode`(p_type_id INT) RETURNS varchar(100)
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: код складского типа, который определяет правила учёта.
-- Пользователь может заводить подчинённые типы со своими кодами: для них
-- берётся ближайший известный код вверх по дереву. NULL — тип не участвует
-- в учёте товара (папка, контракт, счёт-фактура).
-- Используется: WhDoc__OnStatus, WhDoc__Post, WhDoc__CheckStock,
--   WhDoc_CheckExecute, WhDoc_CreateShipment, WhDoc_Create, WhDoc_Update,
--   WhStock__Reserved
-- ---------------------------------------------------------------------
  RETURN (SELECT a.DocumentType_Code
            FROM hubtrade.documenttypes t
            JOIN hubtrade.documenttypes a ON FIND_IN_SET(a.DocumentType_Id, t.ids) > 0
           WHERE t.DocumentType_Id = p_type_id
             AND a.DocumentType_Code IN ('Request_Reserve', 'Request_Shipment', 'Request_Input',
                                         'Order_TransferOut', 'Order_TransferIn', 'Order_WriteOff',
                                         'Order_Surplus', 'Order_Move', 'Inventory_Act')
           ORDER BY FIND_IN_SET(a.DocumentType_Id, t.ids) DESC
           LIMIT 1);
END