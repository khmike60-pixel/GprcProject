CREATE DEFINER=`bookkeep`@`%` PROCEDURE cwatis.DocType_GetChilds(IN Code VARCHAR(250))
begin
	DECLARE v_id INT;

	SET v_id = 
   	(
   		SELECT DocumentType_Id
			FROM cwatis.documenttypes
			WHERE DocumentType_Code = TRIM(Code)
			ORDER BY DocumentType_Id
			LIMIT 1
	);

	select t.*
		from cwatis.documenttypes t
		where FIND_IN_SET(@v_id, t.ids);
END
