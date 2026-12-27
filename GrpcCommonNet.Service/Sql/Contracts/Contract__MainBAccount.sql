CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`Contract__MainBAccount`(p_subj_id INT) RETURNS int
    READS SQL DATA
begin
-- Основной расчётный счёт контрагента для контрактов (как в старом триггере tr_contracts_before_update).
  RETURN (SELECT ba.ID_M_BACCOUNT
            FROM global_db.m_bank_account ba
            LEFT JOIN global_db.m_bank_account_currency mbac ON mbac.ID_M_BACCOUNT = ba.ID_M_BACCOUNT
           WHERE ba.ID_M_SUBJ = p_subj_id AND ba.Type = 0 AND mbac.IsMain AND ba.IsSaleBuy = 1
           LIMIT 1);
END