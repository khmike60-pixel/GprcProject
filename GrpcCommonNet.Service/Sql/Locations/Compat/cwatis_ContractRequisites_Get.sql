CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`ContractRequisites_Get`(IN _ID_M_SUBJ int, IN _ContractId int, IN _BAccountId int, IN _SignId int)
BEGIN
-- Реквизиты сторон договора. Город банка — из global_db.locations
-- (колонка GeoLocation_MCode оставлена для совместимости).
  SELECT
    ba.ID_M_BACCOUNT,
    ba.ID_M_BANK AS BankId,
    b.NameBank,
    b.MFO,
    ba.Account,
    CONCAT(ba.Account, CONCAT(' / ', b.MFO)) AS AccountMFOText,
    ba.ID_M_SUBJ,
    s.MCODE_SUBJ AS MCode_Subj,
    s.TIN_SUBJ AS OrgINN,
    ba.DOpen,
    ba.DClose,
    es.ID_ENT_SIGN,
    es.POST_SIGN,
    es.POST_GEN_SING,
    es.NAME_SIGN,
    es.NAME_GEN_SIGN,
    es.ONBASE_SIGN,
    es.TYPE_SIGN,
    gl.location_name AS GeoLocation_MCode,
    b.Address
  FROM contracts c
    LEFT JOIN global_db.m_bank_account ba ON IFNULL(_BAccountId, 0) = ba.ID_M_BACCOUNT AND ba.Type = 0
    LEFT JOIN global_db.m_bank b ON b.ID_M_BANK = ba.ID_M_BANK
    LEFT JOIN global_db.locations gl ON gl.location_id = b.ID_M_GEOLOCATIONS
    LEFT JOIN global_db.m_subject s ON s.ID_M_SUBJ = _ID_M_SUBJ
    LEFT JOIN global_db.m_entity_signing es ON IFNULL(_SignId, 0) = es.ID_ENT_SIGN AND es.TYPE_SIGN = 0
  WHERE c.contract_id = _ContractId;
END
