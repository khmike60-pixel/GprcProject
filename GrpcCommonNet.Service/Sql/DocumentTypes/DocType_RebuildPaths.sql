CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocType_RebuildPaths`()
begin
-- ---------------------------------------------------------------------
-- Полный пересчёт ids/Parents по всему справочнику (ремонт после
-- ручных правок). Безопасно запускать в любой момент.
-- Приложением не вызывается — служебная.
-- ---------------------------------------------------------------------
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  START TRANSACTION;
  UPDATE hubtrade.documenttypes d
  JOIN (
    WITH RECURSIVE t AS (
      SELECT DocumentType_Id AS id,
             CAST(DocumentType_Id AS CHAR(1000)) AS path,
             CAST(DocumentType_Name AS CHAR(10000)) AS names
        FROM hubtrade.documenttypes WHERE ParentId IS NULL
      UNION ALL
      SELECT c.DocumentType_Id, CONCAT(t.path, ',', c.DocumentType_Id),
             CONCAT(t.names, ' \\ ', c.DocumentType_Name)
        FROM hubtrade.documenttypes c JOIN t ON c.ParentId = t.id
    )
    SELECT id, path, names FROM t
  ) x ON x.id = d.DocumentType_Id
  SET d.ids = x.path,
      d.Parents = x.names;
  COMMIT;
END
