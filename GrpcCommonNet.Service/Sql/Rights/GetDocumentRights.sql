DROP PROCEDURE IF EXISTS hubtrade.GetDocumentRights;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`GetDocumentRights`(
  IN _UserId           INT,
  IN _TypeCode         VARCHAR(100),   -- тип документа; в форме ордера — тип ордера
  IN _LocationFromId   INT,            -- склады и организации документа; 0 — не указано
  IN _LocationToId     INT,
  IN _ContragentFromId INT,
  IN _ContragentToId   INT)
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Права пользователя на документ, наибольшие по субъектам, к складу и
-- организации которых он относится. Строки (Action, Right_Value):
--   ''               — раздел: 0 — недоступен, 10 — просмотр, 30 — редактирование;
--   DRAFT … REVERT   — описанные действия: 30 — разрешено, 0 — нет.
-- Перемещение видят обе стороны, остальное — только своя сторона.
-- Действие без доступа к разделу не действует. Не описанный тип — 30.
-- Использует: v_doc_type_objects, v_doc_type_rights, IsDocInSubject
-- Используется: PermissionRepository.GetDocumentRightsAsync
-- ---------------------------------------------------------------------
  DECLARE v_type_id   INT;
  DECLARE v_object_id INT;

  SELECT t.DocumentType_Id, t.Right_Object_Id INTO v_type_id, v_object_id
    FROM hubtrade.v_doc_type_objects t
   WHERE t.DocumentType_Code = _TypeCode
   LIMIT 1;
  IF v_type_id IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Права: тип документа не найден';
  END IF;

  SET _LocationFromId = NULLIF(_LocationFromId, 0), _LocationToId = NULLIF(_LocationToId, 0),
      _ContragentFromId = NULLIF(_ContragentFromId, 0), _ContragentToId = NULLIF(_ContragentToId, 0);

  WITH subjects AS (
    SELECT r.Subject_Id, r.Subject_IsAdmin, r.Right_Value,
           hubtrade.IsDocInSubject(r.Side, 0, r.Location_Id, r.OurCompany_Id,
                                   _LocationFromId, _LocationToId, _ContragentFromId, _ContragentToId) AS is_own,
           hubtrade.IsDocInSubject(r.Side, r.Is_Transfer, r.Location_Id, r.OurCompany_Id,
                                   _LocationFromId, _LocationToId, _ContragentFromId, _ContragentToId) AS is_seen
      FROM hubtrade.v_doc_type_rights r
     WHERE r.User_Id = _UserId AND r.DocumentType_Id = v_type_id AND r.Right_Value > 0
  )
  SELECT '' AS Action,
         IF(v_object_id IS NULL, 30,
            IFNULL((SELECT MAX(IF(s.is_own = 1, s.Right_Value, IF(s.is_seen = 1, 10, 0))) FROM subjects s), 0)) AS Right_Value
  UNION ALL
  SELECT SUBSTRING_INDEX(o.Right_Object_Code, '.', -1),
         IF(EXISTS (SELECT 1 FROM subjects s
                     WHERE s.is_own = 1
                       AND (s.Subject_IsAdmin = 1
                         OR EXISTS (SELECT 1
                                      FROM hubtrade.subject_roles sr
                                      JOIN hubtrade.role_rights rr ON rr.Role_Id = sr.Role_Id
                                     WHERE sr.Right_Subject_Id = s.Subject_Id
                                       AND rr.Right_Object_Id = o.Right_Object_Id
                                       AND rr.Right_Values_Value > 0))), 30, 0)
    FROM hubtrade.right_objects o
   WHERE o.Right_Object_ParentId = v_object_id
     AND SUBSTRING_INDEX(o.Right_Object_Code, '.', -1)
         IN ('DRAFT', 'CONFIRMED', 'INPROCESS', 'EXECUTED', 'REJECTED', 'CANCELLED', 'REVERT');
end
$$
DELIMITER ;
