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
