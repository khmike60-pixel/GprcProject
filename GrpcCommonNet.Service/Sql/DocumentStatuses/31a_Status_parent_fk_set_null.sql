-- 31a. Исправление к скрипту 31: внешний ключ на родителя статуса — ON DELETE SET NULL.
--      Без этого не удаляется тип документа: его статусы удаляются каскадом,
--      а ссылки дочерних статусов на родителей это блокируют.
--      Отдельный статус-родитель по-прежнему не удаляет DocStatus_Delete (скрипт 32).

ALTER TABLE cwatis.documentstatuses
  DROP FOREIGN KEY fk_documentstatuses_parent;

ALTER TABLE cwatis.documentstatuses
  ADD CONSTRAINT fk_documentstatuses_parent FOREIGN KEY (Parent_Status_Id)
      REFERENCES cwatis.documentstatuses (DocumentStatus_Id) ON DELETE SET NULL;

-- проверка: delete_rule = SET NULL
SELECT constraint_name, delete_rule
  FROM information_schema.referential_constraints
 WHERE constraint_schema = 'cwatis' AND constraint_name = 'fk_documentstatuses_parent';
