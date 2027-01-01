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
        /// Строки сохраняются отдельно и сразу: AddLinesAsync, UpdateLineAsync, UpdateLinesAsync, DeleteLinesAsync.
        /// </summary>
        public static readonly string[] HeaderMask =
        {
            "number", "date", "date_plan", "reserve_days",
            "contragent_from", "contragent_to", "via_contragent", "location_from", "location_to", "comment"
        };

        /// <summary>Поле шапки, которое можно менять и в статусе CONFIRMED (кладовщик указывает при исполнении).</summary>
        public static readonly string[] ViaMask = { "via_contragent" };

        /// <summary>Фактическая дата исполнения: в ордере на отгрузку и на поступление, до исполнения.</summary>
        public static readonly string[] DateFactMask = { "date_fact" };

        /// <summary>Поля строки, которые меняются вместе с кол-вом, ценой или % НДС (суммы считает клиент).</summary>
        public static readonly string[] LineAmountFields = { "quantity", "price", "vat_prc", "amount", "sum_vat", "sum" };

        /// <summary>Список документов (заголовки и итоги, без строк).</summary>
        public static async Task<List<WhDocument>> GetListAsync(WhDocumentFilterRequest filter) =>
            (await GetListWithViewAsync(filter)).Documents;

        /// <summary>
        /// Список документов и представление списка: type_code — ордер-представление
        /// (документы базового типа без черновиков) — его тип, иначе null.
        /// </summary>
        public static async Task<(List<WhDocument> Documents, DocumentType? View)> GetListWithViewAsync(WhDocumentFilterRequest filter)
        {
            ListWhDocumentResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.WhDocument.GetWhDocumentsAsync(filter).ResponseAsync);
            Check(response.Result);
            return (response.Documents.ToList(), response.View);
        }

        /// <summary>Один документ со строками.</summary>
        public static async Task<WhDocument> GetAsync(int id)
        {
            var request = new WhDocumentRequest { Id = id };
            WhDocumentResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.WhDocument.GetWhDocumentAsync(request).ResponseAsync);
            Check(response.Result);
            return response.Document;
        }

        /// <summary>
        /// Сохранение: Id = 0 — создание, иначе изменение полей mask (по умолчанию HeaderMask;
        /// строки не меняются). Возвращает документ, перечитанный сервером из БД.
        /// </summary>
        public static async Task<WhDocument> SaveAsync(WhDocument document, IEnumerable<string>? mask = null)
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
                request.FieldMask.Paths.AddRange(mask ?? HeaderMask);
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

        #region Статусы

        /// <summary>Статус документа в представлении: текущий, история, переходы пользователя.</summary>
        public static async Task<DocumentStatusInfo> GetStatusAsync(int id, int viewTypeId)
        {
            var request = new DocumentStatusRequest { DocumentId = id, ViewTypeId = viewTypeId };
            DocumentStatusInfoResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.WhDocument.GetWhDocumentStatusAsync(request).ResponseAsync);
            Check(response.Result);
            return response.Info;
        }

        /// <summary>
        /// Откат последнего перехода статуса. expectedStatusId — статус, который видел пользователь.
        /// Возвращает изменённые и удалённые документы.
        /// </summary>
        public static async Task<RevertWhDocumentStatusResponse> RevertStatusAsync(int documentId, int expectedStatusId)
        {
            var request = new RevertWhDocumentStatusRequest { DocumentId = documentId, ExpectedStatusId = expectedStatusId };
            RevertWhDocumentStatusResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.WhDocument.RevertWhDocumentStatusAsync(request).ResponseAsync);
            Check(response.Result);
            return response;
        }

        /// <summary>
        /// Перевод документа в другой статус (один переход). Возвращает статус, перечитанный из БД,
        /// и связанные документы, которые могли измениться (перемещение).
        /// </summary>
        public static async Task<DocumentStatusInfo> SetStatusAsync(SetStatusRequest request)
        {
            DocumentStatusInfoResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.WhDocument.SetWhDocumentStatusAsync(request).ResponseAsync);
            Check(response.Result);
            return response.Info;
        }

        /// <summary>Замечания перед переводом документа в статус (ничего не меняет). Пусто — замечаний нет.</summary>
        public static async Task<List<WhStatusCheckItem>> CheckStatusAsync(int documentId, int toStatusId, DateTime date)
        {
            var request = new CheckWhDocumentStatusRequest
            {
                DocumentId = documentId,
                ToStatusId = toStatusId,
                StatusDate = Timestamp.FromDateTime(DateTime.SpecifyKind(date, DateTimeKind.Local).ToUniversalTime())
            };
            CheckWhDocumentStatusResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.WhDocument.CheckWhDocumentStatusAsync(request).ResponseAsync);
            Check(response.Result);
            return response.Items.ToList();
        }

        /// <summary>Создаёт черновик «Заявки на отгрузку» из исполненной брони и возвращает его.</summary>
        public static async Task<WhDocument> CreateShipmentAsync(int reserveId)
        {
            var request = new CreateShipmentFromReserveRequest { ReserveId = reserveId };
            WhDocumentResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.WhDocument.CreateShipmentFromReserveAsync(request).ResponseAsync);
            Check(response.Result);
            return response.Document;
        }

        #endregion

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

        /// <summary>
        /// Изменяет одни и те же поля нескольких строк документа — все или ни одной.
        /// Возвращает документ, перечитанный из БД.
        /// </summary>
        public static async Task<WhDocument> UpdateLinesAsync(int documentId, IEnumerable<WhDocumentLine> lines, IEnumerable<string> fields)
        {
            var request = new UpdateWhDocumentLinesRequest { DocumentId = documentId, FieldMask = new FieldMask() };
            request.Lines.AddRange(lines);
            request.FieldMask.Paths.AddRange(fields);
            WhDocumentResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.WhDocument.UpdateWhDocumentLinesAsync(request).ResponseAsync);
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
