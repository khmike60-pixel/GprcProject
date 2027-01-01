-- =====================================================================
-- 67. Права начинают действовать: чтение прав и отбор складских документов
-- ---------------------------------------------------------------------
-- Выполнять после 66, до запуска нового сервера. Меняется только hubtrade;
-- таблиц, данных и триггеров нет.
--   * v_doc_type_objects — объект прав типа документа и сторона проверки.
--   * v_doc_type_rights  — права субъектов на разделы типов документов.
--   * IsPlaceInSubject, IsDocInSubject — относится ли документ к субъекту.
--   * GetUserRights      — права на разделы (списки, меню).
--   * GetDocumentRights  — права на документ с учётом склада и организации.
-- Скрипт можно выполнить повторно.
-- =====================================================================
SET NAMES utf8mb4;
SET @old_mode = @@SESSION.sql_mode;
SET SESSION sql_mode = 'STRICT_TRANS_TABLES';

CREATE OR REPLACE DEFINER=`bookkeep`@`%` SQL SECURITY DEFINER VIEW `hubtrade`.`v_doc_type_objects` AS
-- Объект прав каждого типа документа и сторона, по которой ищутся права.
-- Right_Object_Id: свой объект Doc.<код>, нет — ближайшего родителя; NULL — тип в правах не описан.
-- Side: OUT — склад и организация отправителя, IN — получателя, ANY — какая указана.
-- Is_Transfer: перемещение, документ видят обе стороны.
SELECT t.DocumentType_Id, t.DocumentType_Code,
       (SELECT o.Right_Object_Id
          FROM hubtrade.documenttypes a
          JOIN hubtrade.right_objects o ON o.Right_Object_Code = CONCAT('Doc.', a.DocumentType_Code)
         WHERE FIND_IN_SET(a.DocumentType_Id, t.ids) > 0
         ORDER BY FIND_IN_SET(a.DocumentType_Id, t.ids) DESC
         LIMIT 1) AS Right_Object_Id,
       CASE
         WHEN EXISTS (SELECT 1 FROM hubtrade.documenttypes a
                       WHERE a.DocumentType_Code = 'WhOutgoing' AND FIND_IN_SET(a.DocumentType_Id, t.ids) > 0) THEN 'OUT'
         WHEN EXISTS (SELECT 1 FROM hubtrade.documenttypes a
                       WHERE a.DocumentType_Code = 'WhIncoming' AND FIND_IN_SET(a.DocumentType_Id, t.ids) > 0) THEN 'IN'
         ELSE 'ANY'
       END AS Side,
       EXISTS (SELECT 1 FROM hubtrade.documenttypes a
                WHERE a.DocumentType_Code IN ('Order_TransferOut', 'Order_TransferIn', 'Order_Move')
                  AND FIND_IN_SET(a.DocumentType_Id, t.ids) > 0) AS Is_Transfer
  FROM hubtrade.documenttypes t;

CREATE OR REPLACE DEFINER=`bookkeep`@`%` SQL SECURITY DEFINER VIEW `hubtrade`.`v_doc_type_rights` AS
-- Право каждого субъекта на раздел каждого типа документа: наибольшее по ролям, у администратора — 30.
-- Типов, не описанных в объектах прав, здесь нет: они не ограничены.
SELECT s.Subject_UserId AS User_Id, s.Subject_Id, s.Subject_IsAdmin, s.Location_Id, s.OurCompany_Id,
       t.DocumentType_Id, t.DocumentType_Code, t.Right_Object_Id, t.Side, t.Is_Transfer,
       IF(s.Subject_IsAdmin = 1, 30,
          IFNULL((SELECT MAX(rr.Right_Values_Value)
                    FROM hubtrade.subject_roles sr
                    JOIN hubtrade.role_rights rr ON rr.Role_Id = sr.Role_Id
                   WHERE sr.Right_Subject_Id = s.Subject_Id
                     AND rr.Right_Object_Id = t.Right_Object_Id), 0)) AS Right_Value
  FROM hubtrade.right_subjects s
  JOIN hubtrade.v_doc_type_objects t ON t.Right_Object_Id IS NOT NULL;

DROP FUNCTION IF EXISTS hubtrade.IsPlaceInSubject;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`IsPlaceInSubject`(
  _LocationId    INT,      -- склад, город, регион или страна субъекта; NULL — любой
  _OurCompanyId  INT,      -- организация субъекта; NULL — любая
  _DocLocationId INT,      -- место одной стороны документа; NULL — не указано
  _DocCompanyId  INT) RETURNS TINYINT(1)
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- 1, если место и организация одной стороны документа входят в субъект.
-- Не указанное в документе подходит любому субъекту.
-- Используется: IsDocInSubject
-- ---------------------------------------------------------------------
  IF _OurCompanyId IS NOT NULL AND _DocCompanyId IS NOT NULL AND _OurCompanyId <> _DocCompanyId THEN
    RETURN 0;
  END IF;
  IF _LocationId IS NULL OR _DocLocationId IS NULL OR _LocationId = _DocLocationId THEN
    RETURN 1;
  END IF;
  RETURN EXISTS (SELECT 1 FROM global_db.locations l
                  WHERE l.location_id = _DocLocationId AND FIND_IN_SET(_LocationId, l.location_ids) > 0);
end
$$
DELIMITER ;

DROP FUNCTION IF EXISTS hubtrade.IsDocInSubject;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`IsDocInSubject`(
  _Side             VARCHAR(3),    -- v_doc_type_objects.Side
  _BothSides        TINYINT(1),    -- 1 — подходит любая сторона (просмотр перемещения)
  _LocationId       INT,           -- склад, город, регион или страна субъекта; NULL — любой
  _OurCompanyId     INT,           -- организация субъекта; NULL — любая
  _LocationFromId   INT,           -- документ; NULL — не указано, подходит любой субъект
  _LocationToId     INT,
  _ContragentFromId INT,
  _ContragentToId   INT) RETURNS TINYINT(1)
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- 1, если документ относится к складу и организации субъекта. Место
-- документа внутри склада (города, страны) субъекта тоже подходит.
-- Используется: GetDocumentRights, WhDocumentRepository.GetListAsync
-- ---------------------------------------------------------------------
  DECLARE v_location INT;
  DECLARE v_company  INT;

  IF _LocationId IS NULL AND _OurCompanyId IS NULL THEN
    RETURN 1;
  END IF;

  IF _BothSides = 1 THEN
    RETURN hubtrade.IsPlaceInSubject(_LocationId, _OurCompanyId, _LocationFromId, _ContragentFromId)
        OR hubtrade.IsPlaceInSubject(_LocationId, _OurCompanyId, _LocationToId, _ContragentToId);
  END IF;

  SET v_location = CASE _Side WHEN 'OUT' THEN _LocationFromId WHEN 'IN' THEN _LocationToId
                              ELSE COALESCE(_LocationFromId, _LocationToId) END,
      v_company  = CASE _Side WHEN 'OUT' THEN _ContragentFromId WHEN 'IN' THEN _ContragentToId
                              ELSE COALESCE(_ContragentFromId, _ContragentToId) END;
  RETURN hubtrade.IsPlaceInSubject(_LocationId, _OurCompanyId, v_location, v_company);
end
$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.GetUserRights;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`GetUserRights`(
  IN _UserId INT,
  IN _Codes  JSON)      -- коды объектов прав: ["WhStock", "Doc.Request_Input"]
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Права пользователя на объекты: наибольшее по всем его субъектам. Для форм
-- списков и меню; права на конкретный документ — GetDocumentRights.
-- Объект ищется в локальных правах (у типа документа — и ближайший родитель),
-- затем в глобальных. Не описан нигде — не ограничен (30).
-- Используется: PermissionRepository.GetUserRightsAsync
-- ---------------------------------------------------------------------
  WITH codes AS (
    SELECT DISTINCT j.code
      FROM JSON_TABLE(_Codes, '$[*]' COLUMNS (code VARCHAR(100) CHARACTER SET utf8mb4 PATH '$')) j
  ), objects AS (
    SELECT c.code,
           COALESCE((SELECT o.Right_Object_Id FROM hubtrade.right_objects o
                      WHERE o.Right_Object_Code = c.code LIMIT 1),
                    (SELECT t.Right_Object_Id FROM hubtrade.v_doc_type_objects t
                      WHERE CONCAT('Doc.', t.DocumentType_Code) = c.code LIMIT 1)) AS local_id,
           (SELECT g.Right_Object_Id FROM global_db.right_objects g
             WHERE CONVERT(g.Right_Object_Code USING utf8mb4) COLLATE utf8mb4_0900_ai_ci = c.code LIMIT 1) AS global_id
      FROM codes c
  )
  SELECT o.code AS Code,
         CASE
           WHEN o.local_id IS NOT NULL THEN
             IF(EXISTS (SELECT 1 FROM hubtrade.right_subjects s WHERE s.Subject_UserId = _UserId AND s.Subject_IsAdmin = 1), 30,
                IFNULL((SELECT MAX(rr.Right_Values_Value)
                          FROM hubtrade.right_subjects s
                          JOIN hubtrade.subject_roles sr ON sr.Right_Subject_Id = s.Subject_Id
                          JOIN hubtrade.role_rights rr ON rr.Role_Id = sr.Role_Id
                         WHERE s.Subject_UserId = _UserId AND rr.Right_Object_Id = o.local_id), 0))
           WHEN o.global_id IS NOT NULL THEN
             IF(EXISTS (SELECT 1 FROM global_db.right_subjects s WHERE s.Subject_UserId = _UserId AND s.Subject_IsAdmin = 1), 30,
                IFNULL((SELECT MAX(rr.Right_Values_Value)
                          FROM global_db.right_subjects s
                          JOIN global_db.subject_roles sr ON sr.Right_Subject_Id = s.Subject_Id
                          JOIN global_db.role_rights rr ON rr.Role_Id = sr.Role_Id
                         WHERE s.Subject_UserId = _UserId AND rr.Right_Object_Id = o.global_id), 0))
           ELSE 30
         END AS Right_Value
    FROM objects o;
end
$$
DELIMITER ;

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

SET SESSION sql_mode = @old_mode;

-- ---------------------------------------------------------------------
-- Проверка
-- ---------------------------------------------------------------------
SELECT 'процедур и функций не хватает' AS check_name, 4 - COUNT(*) AS must_be_0
  FROM information_schema.ROUTINES
 WHERE ROUTINE_SCHEMA = 'hubtrade'
   AND ROUTINE_NAME IN ('IsPlaceInSubject', 'IsDocInSubject', 'GetUserRights', 'GetDocumentRights')
UNION ALL
SELECT 'складских типов без объекта прав', COUNT(*)
  FROM hubtrade.v_doc_type_objects t
  JOIN hubtrade.documenttypes d ON d.DocumentType_Id = t.DocumentType_Id
  JOIN hubtrade.documenttypes w ON w.DocumentType_Code = 'WhDocuments' AND FIND_IN_SET(w.DocumentType_Id, d.ids) > 0
 WHERE t.Right_Object_Id IS NULL;

-- Кто какие складские документы увидит (для сведения): число видов документов
SELECT u.UserName AS user_name, MAX(r.Subject_IsAdmin) AS is_admin,
       COUNT(DISTINCT IF(r.Right_Value >= 10, r.DocumentType_Id, NULL)) AS can_view,
       COUNT(DISTINCT IF(r.Right_Value >= 30, r.DocumentType_Id, NULL)) AS can_edit
  FROM hubtrade.v_doc_type_rights r
  JOIN refers.m_user u ON u.UserId = r.User_Id
  JOIN hubtrade.documenttypes d ON d.DocumentType_Id = r.DocumentType_Id
  JOIN hubtrade.documenttypes w ON w.DocumentType_Code = 'WhDocuments' AND FIND_IN_SET(w.DocumentType_Id, d.ids) > 0
 GROUP BY u.UserId, u.UserName
 ORDER BY can_view DESC, u.UserName;
