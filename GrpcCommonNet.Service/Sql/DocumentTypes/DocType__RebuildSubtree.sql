CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocType__RebuildSubtree`(IN p_id INT)
begin
-- ---------------------------------------------------------------------
-- Пересчёт ids/Parents у узла и всех его потомков (внутренняя).
-- Путь узла строится от его текущего родителя.
-- Транзакцией не управляет: вызывается из DocType_Create,
-- DocType_Update, DocType_Move, DocType_Rename.
-- ---------------------------------------------------------------------
  UPDATE hubtrade.documenttypes d
  JOIN (
    WITH RECURSIVE t AS (
      SELECT n.DocumentType_Id AS id,
             CAST(IF(p.DocumentType_Id IS NULL, n.DocumentType_Id,
                     CONCAT(p.ids, ',', n.DocumentType_Id)) AS CHAR(1000)) AS path,
             CAST(IF(p.DocumentType_Id IS NULL, n.DocumentType_Name,
                     CONCAT(p.Parents, ' \\ ', n.DocumentType_Name)) AS CHAR(10000)) AS names
        FROM hubtrade.documenttypes n
        LEFT JOIN hubtrade.documenttypes p ON p.DocumentType_Id = n.ParentId
       WHERE n.DocumentType_Id = p_id
      UNION ALL
      SELECT c.DocumentType_Id,
             CONCAT(t.path, ',', c.DocumentType_Id),
             CONCAT(t.names, ' \\ ', c.DocumentType_Name)
        FROM hubtrade.documenttypes c
        JOIN t ON c.ParentId = t.id
    )
    SELECT id, path, names FROM t
  ) x ON x.id = d.DocumentType_Id
  SET d.ids = x.path,
      d.Parents = x.names;
END
