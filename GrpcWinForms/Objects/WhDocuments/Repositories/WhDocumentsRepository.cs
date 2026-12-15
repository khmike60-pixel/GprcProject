using Google.Protobuf.WellKnownTypes;
using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.WhDocument;
using GrpcWinForms.GrpcUtils;

namespace GrpcWinForms.Objects.WhDocuments.Repositories
{
    /// <summary>
    /// Вызовы сервиса складских документов (WhDocumentServices).
    /// Ошибка сервера (Result.Status != Ok) — исключение с текстом сервера.
    /// </summary>
    public static class WhDocumentsRepository
    {
        /// <summary>
        /// Поля шапки, которые меняет форма документа (маска Update).
        /// Строки сохраняются отдельно и сразу: AddLinesAsync, UpdateLineAsync, DeleteLinesAsync.
        /// </summary>
        public static readonly string[] HeaderMask =
        {
            "number", "date", "date_operation", "contragent_from", "contragent_to", "location_from", "location_to"
        };

        /// <summary>Поля строки, которые меняются вместе с кол-вом, ценой или % НДС (суммы считает клиент).</summary>
        public static readonly string[] LineAmountFields = { "quantity", "price", "vat_prc", "amount", "sum_vat", "sum" };

        /// <summary>Список документов (заголовки и итоги, без строк).</summary>
        public static async Task<List<WhDocument>> GetListAsync(WhDocumentFilterRequest filter)
        {
            ListWhDocumentResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.WhDocument.GetWhDocumentsAsync(filter).ResponseAsync);
            Check(response.Result);
            return response.Documents.ToList();
        }

        /// <summary>Один документ со строками и датами статусов.</summary>
        public static async Task<WhDocument> GetAsync(int id)
        {
            var request = new WhDocumentRequest { Id = id };
            WhDocumentResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.WhDocument.GetWhDocumentAsync(request).ResponseAsync);
            Check(response.Result);
            return response.Document;
        }

        /// <summary>
        /// Сохранение: Id = 0 — создание, иначе изменение полей HeaderMask (строки не меняются).
        /// Возвращает документ, перечитанный сервером из БД.
        /// </summary>
        public static async Task<WhDocument> SaveAsync(WhDocument document)
        {
            var request = new SaveWhDocumentRequest { Document = document };
            WhDocumentResponse response;

            if (document.Id == 0)
            {
                response = await GrpcRetry.CallAsync(() =>
                    GrpcClients.GrpcClients.WhDocument.CreateWhDocumentAsync(request).ResponseAsync);
            }
            else
            {
                request.FieldMask = new FieldMask();
                request.FieldMask.Paths.AddRange(HeaderMask);
                response = await GrpcRetry.CallAsync(() =>
                    GrpcClients.GrpcClients.WhDocument.UpdateWhDocumentAsync(request).ResponseAsync);
            }

            Check(response.Result);
            return response.Document;
        }

        /// <summary>Удаление списка документов одним вызовом. Возвращает не удалённые (id и причина).</summary>
        public static async Task<List<UndeletedItem>> DeleteAsync(IEnumerable<int> ids)
        {
            var request = new DeleteIdsWhDocumentRequest();
            request.Ids.AddRange(ids);
            UndeletedIdsWhDocumentResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.WhDocument.DeleteIdsWhDocumentAsync(request).ResponseAsync);
            Check(response.Result);
            return response.Undeleted.ToList();
        }

        /// <summary>Перевод документа в статус. Возвращает документ, перечитанный из БД.</summary>
        public static async Task<WhDocument> SetStatusAsync(int id, int statusId)
        {
            var request = new SetWhDocumentStatusRequest { Id = id, StatusId = statusId };
            WhDocumentResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.WhDocument.SetWhDocumentStatusAsync(request).ResponseAsync);
            Check(response.Result);
            return response.Document;
        }

        #region Строки сохранённого документа

        /// <summary>Добавляет строки в конец документа. Возвращает документ, перечитанный из БД.</summary>
        public static async Task<WhDocument> AddLinesAsync(int documentId, IEnumerable<WhDocumentLine> lines)
        {
            var request = new CreateWhDocumentLinesRequest { DocumentId = documentId };
            request.Lines.AddRange(lines);
            WhDocumentResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.WhDocument.CreateWhDocumentLinesAsync(request).ResponseAsync);
            Check(response.Result);
            return response.Document;
        }

        /// <summary>Изменяет поля строки. Возвращает документ, перечитанный из БД.</summary>
        public static async Task<WhDocument> UpdateLineAsync(WhDocumentLine line, IEnumerable<string> fields)
        {
            var request = new UpdateWhDocumentLineRequest { Line = line, FieldMask = new FieldMask() };
            request.FieldMask.Paths.AddRange(fields);
            WhDocumentResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.WhDocument.UpdateWhDocumentLineAsync(request).ResponseAsync);
            Check(response.Result);
            return response.Document;
        }

        /// <summary>Удаляет строки документа одним вызовом. Возвращает документ и не удалённые строки.</summary>
        public static async Task<(WhDocument Document, List<UndeletedItem> Undeleted)> DeleteLinesAsync(int documentId, IEnumerable<int> ids)
        {
            var request = new DeleteIdsWhDocumentLineRequest { DocumentId = documentId };
            request.Ids.AddRange(ids);
            DeleteIdsWhDocumentLineResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.WhDocument.DeleteIdsWhDocumentLineAsync(request).ResponseAsync);
            Check(response.Result);
            return (response.Document, response.Undeleted.ToList());
        }

        #endregion

        private static void Check(Result? result)
        {
            if (result != null && result.Status != GrpcCommonNet.Library.Common.Status.Ok)
                throw new InvalidOperationException(string.IsNullOrWhiteSpace(result.Message)
                    ? $"Ошибка сервера ({result.Status})"
                    : result.Message);
        }
    }
}
