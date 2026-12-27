CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`Contract__MainSign`(p_subj_id INT) RETURNS int
    READS SQL DATA
begin
-- Основной подписант контрагента (как в старом триггере tr_contracts_before_update).
  RETURN (SELECT es.ID_ENT_SIGN
            FROM global_db.m_entity_signing es
           WHERE es.ID_M_SUBJ = p_subj_id AND es.IS_MAIN_SIGN AND es.TYPE_SIGN = 0
           LIMIT 1);
END