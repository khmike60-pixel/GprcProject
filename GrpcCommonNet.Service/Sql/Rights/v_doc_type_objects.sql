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
