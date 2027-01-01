CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`GetAllowedWarehouses`(
  IN _UserId INT,
  IN _Code   VARCHAR(100),       -- объект прав: WhStock, Doc.Request_Input
  IN _Value  INT)                -- наименьшее право: 10 — просмотр, 30 — редактирование
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Склады (Location_Id), на которых у пользователя есть право _Value на объект
-- _Code: по субъектам с подходящей ролью. Субъект без склада — все склады,
-- субъект города или региона — склады внутри него. Организация субъекта не
-- учитывается: она проверяется при записи документа (GetDocumentRights).
-- Тип документа без своего объекта прав берёт права ближайшего родителя.
-- Объект не описан в локальных правах — все склады.
-- Использует: v_doc_type_objects
-- Используется: AllowedWarehouses.ReadAsync (выбор склада в документах, остатки)
-- ---------------------------------------------------------------------
  DECLARE v_object_id INT;

  SET v_object_id = COALESCE(
    (SELECT o.Right_Object_Id FROM hubtrade.right_objects o WHERE o.Right_Object_Code = _Code LIMIT 1),
    (SELECT t.Right_Object_Id FROM hubtrade.v_doc_type_objects t WHERE CONCAT('Doc.', t.DocumentType_Code) = _Code LIMIT 1));

  SELECT l.location_id AS Location_Id
    FROM global_db.locations l
   WHERE l.location_type = 2
     AND (v_object_id IS NULL
       OR EXISTS (SELECT 1
                    FROM hubtrade.right_subjects s
                   WHERE s.Subject_UserId = _UserId
                     AND (s.Location_Id IS NULL OR FIND_IN_SET(s.Location_Id, l.location_ids) > 0)
                     AND (s.Subject_IsAdmin = 1
                       OR EXISTS (SELECT 1
                                    FROM hubtrade.subject_roles sr
                                    JOIN hubtrade.role_rights rr ON rr.Role_Id = sr.Role_Id
                                   WHERE sr.Right_Subject_Id = s.Subject_Id
                                     AND rr.Right_Object_Id = v_object_id
                                     AND rr.Right_Values_Value >= _Value))));
end