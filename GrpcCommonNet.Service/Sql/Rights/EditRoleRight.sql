CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`EditRoleRight`(
  IN _RoleId       INT,
  IN _RightId      INT,             -- объект права
  IN _Value        INT,             -- уровень (right_values); у действия — 0 или 30
  IN _CheckValue   TINYINT(1),      -- проверяет
  IN _ApproveValue TINYINT(1),      -- утверждает
  IN _WithNested   TINYINT(1))      -- 1 — тот же уровень всем вложенным разделам
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Право роли на объект.
--   * Уровень передаётся только вложенным разделам, действия разрешаются
--     по одному.
--   * Раздел стал недоступен — его действия тоже запрещаются.
--   * Действие можно разрешить, только если доступен его раздел.
--   * Отметки «Проверено» и «Утверждено» у роли снимаются.
-- Возвращает два набора: запись роли; права на объект и вложенные.
-- Использует: GetRoleRights
-- Используется: PermissionRepository.EditRoleRightAsync
-- ---------------------------------------------------------------------
  DECLARE v_found     INT DEFAULT 0;
  DECLARE v_is_action TINYINT(1);
  DECLARE v_parent_id INT;
  DECLARE v_enable    TINYINT(1);

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  SET _Value = IFNULL(_Value, 0), _CheckValue = IFNULL(_CheckValue, 0), _ApproveValue = IFNULL(_ApproveValue, 0);

  START TRANSACTION;

  IF NOT EXISTS (SELECT 1 FROM hubtrade.roles r WHERE r.Role_Id = _RoleId) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Роль не найдена: её уже удалили';
  END IF;

  SELECT COUNT(*), MAX(o.Right_Object_IsAction), MAX(o.Right_Object_ParentId), MAX(o.Right_Object_CheckAndApproveEnable)
    INTO v_found, v_is_action, v_parent_id, v_enable
    FROM hubtrade.right_objects o
   WHERE o.Right_Object_Id = _RightId;
  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Объект права не найден: его уже удалили';
  END IF;

  IF v_is_action = 1 AND _Value NOT IN (0, 30) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Действие можно только разрешить или запретить';
  END IF;
  IF v_is_action = 1 AND _Value > 0 AND NOT EXISTS (
       SELECT 1 FROM hubtrade.role_rights rr
        WHERE rr.Role_Id = _RoleId AND rr.Right_Object_Id = v_parent_id AND rr.Right_Values_Value > 0) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Раздел недоступен роли. Сначала дайте доступ к нему.';
  END IF;
  IF (_CheckValue = 1 OR _ApproveValue = 1) AND IFNULL(v_enable, 0) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Проверка и утверждение у этого объекта не предусмотрены';
  END IF;
  IF (_CheckValue = 1 OR _ApproveValue = 1) AND _Value = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Объект недоступен роли. Сначала дайте доступ к нему.';
  END IF;

  IF _Value = 0 THEN
    -- Объект (и вложенные разделы) вместе с действиями этих разделов
    DELETE rr
      FROM hubtrade.role_rights rr
      JOIN hubtrade.right_objects o ON o.Right_Object_Id = rr.Right_Object_Id
     WHERE rr.Role_Id = _RoleId
       AND (o.Right_Object_Id = _RightId
         OR (_WithNested = 1 AND FIND_IN_SET(_RightId, o.Right_Object_ParentIds) > 0)
         OR (o.Right_Object_IsAction = 1 AND o.Right_Object_ParentId = _RightId));
  ELSE
    INSERT INTO hubtrade.role_rights
      (Role_Id, Right_Object_Id, Right_Values_Value, Role_Right_CheckValue, Role_Right_ApproveValue)
    VALUES (_RoleId, _RightId, _Value, _CheckValue, _ApproveValue)
    ON DUPLICATE KEY UPDATE Right_Values_Value = _Value,
                            Role_Right_CheckValue = _CheckValue,
                            Role_Right_ApproveValue = _ApproveValue;

    IF _WithNested = 1 THEN
      INSERT INTO hubtrade.role_rights (Role_Id, Right_Object_Id, Right_Values_Value)
      SELECT _RoleId, o.Right_Object_Id, _Value
        FROM hubtrade.right_objects o
       WHERE o.Right_Object_IsAction = 0 AND o.Right_Object_Id <> _RightId
         AND FIND_IN_SET(_RightId, o.Right_Object_ParentIds) > 0
      ON DUPLICATE KEY UPDATE Right_Values_Value = _Value;
    END IF;
  END IF;

  UPDATE hubtrade.roles
     SET Role_Checked = 0, Role_CheckedBy = NULL, Role_Approved = 0, Role_ApprovedBy = NULL
   WHERE Role_Id = _RoleId;

  COMMIT;

  SELECT r.* FROM hubtrade.roles r WHERE r.Role_Id = _RoleId;
  CALL hubtrade.GetRoleRights(_RoleId, _RightId);
end
