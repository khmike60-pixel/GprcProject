CREATE OR REPLACE DEFINER=`bookkeep`@`%` VIEW hubtrade.v_wh_documents AS
-- Складской документ: реестр (doc_registry) + wh_documents, прежние имена колонок.
-- Используется: WhDocumentRepository
SELECT d.WhDocument_Id, d.WhDocument_DatePlan, d.WhDocument_DateFact, d.Reserve_Days, d.Reserve_Date_From, d.Reserve_Date_To,
       d.ViaContragent_Id, d.IsOwnTransfer, d.Request_Id, d.WhDocument_Comment,
       r.DocumentType_Id, r.DocumentStatus_Id, s.DocumentStatus_Code AS Status_Code, s.DocumentStatus_Name AS Status_Name,
       s.DocumentStatus_Short AS Status_Short, r.Status_Date, r.Doc_Number AS WhDocument_Number, r.Doc_Date AS WhDocument_Date,
       r.ContragentFrom_Id, r.ContragentTo_Id, r.LocationFrom_Id, r.LocationTo_Id, r.Contract_Id, r.Basis_Id, r.CurrencyId,
       r.Sum_NoVat, r.Sum_Vat, r.Sum_Total,
       r.create_at, r.create_by, r.create_userid, r.update_at, r.update_by, r.update_userid
  FROM hubtrade.wh_documents d
  JOIN hubtrade.doc_registry r ON r.Doc_Id = d.WhDocument_Id
  JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id;