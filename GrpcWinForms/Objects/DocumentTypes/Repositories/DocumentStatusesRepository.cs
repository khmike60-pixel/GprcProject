using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.DocumentStatus;
using GrpcWinForms.GrpcUtils;

namespace GrpcWinForms.Objects.DocumentTypes.Repositories
{
    public class DocumentStatusesRepository : IDocumentStatusesRepository
    {
        public async Task<List<DocumentStatus>> GetByTypeAsync(int documentTypeId)
        {
            var request = new DocumentStatusFilterRequest { DocumentTypeId = documentTypeId };

            ListDocumentStatusResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.DocumentStatus.GetDocumentStatusesAsync(request).ResponseAsync);

            response.Result.EnsureOk(
                "Не удалось получить статусы документов.",
                "Ошибка при получении статусов документов");

            return response.DocumentStatuses.ToList();
        }

        public async Task<DocumentStatus> CreateAsync(DocumentStatus status)
        {
            var request = new CreateDocumentStatusRequest { DocumentStatus = status };

            DocumentStatusResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.DocumentStatus.CreateDocumentStatusAsync(request).ResponseAsync);

            response.Result.EnsureOk(
                "Добавить статус документа не удалось.",
                "Ошибка при создании статуса документа");

            return response.DocumentStatus ?? throw new Exception("Сервер не вернул созданный статус документа.");
        }

        public async Task<DocumentStatus> UpdateAsync(DocumentStatus status, int viewTypeId = 0)
        {
            var request = new UpdateDocumentStatusRequest { DocumentStatus = status, ViewTypeId = viewTypeId };

            DocumentStatusResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.DocumentStatus.UpdateDocumentStatusAsync(request).ResponseAsync);

            response.Result.EnsureOk(
                "Изменить статус документа не удалось.",
                "Ошибка при изменении статуса документа");

            return response.DocumentStatus ?? throw new Exception("Сервер не вернул изменённый статус документа.");
        }

        public async Task<List<UndeletedItem>> DeleteAsync(IEnumerable<int> ids)
        {
            var request = new DeleteIdsDocumentStatusRequest();
            request.Ids.AddRange(ids);

            UndeletedIdsDocumentStatusResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.DocumentStatus.DeleteIdsDocumentStatusAsync(request).ResponseAsync);

            // Частичное удаление — не ошибка вызова: сервер возвращает Ok и список неудалённых с причиной.
            response.Result.EnsureOk(
                "Удалить статусы документов не удалось.",
                "Ошибка при удалении статусов документов");

            return response.Undeleted.ToList();
        }

        public async Task<List<DocumentStatusTransition>> GetTransitionsAsync(int viewTypeId)
        {
            var request = new DocumentStatusFilterRequest { DocumentTypeId = viewTypeId };

            ListDocumentStatusTransitionResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.DocumentStatus.GetDocumentStatusTransitionsAsync(request).ResponseAsync);

            response.Result.EnsureOk(
                "Не удалось получить переходы статусов.",
                "Ошибка при получении переходов статусов");

            return response.Transitions.ToList();
        }

        public async Task<List<DocumentStatusTransition>> SetTransitionsAsync(int viewTypeId, int fromStatusId,
            IEnumerable<int> toStatusIds, IEnumerable<int> systemStatusIds)
        {
            var request = new SetDocumentStatusTransitionsRequest { ViewTypeId = viewTypeId, FromStatusId = fromStatusId };
            request.ToStatusIds.AddRange(toStatusIds);
            request.SystemStatusIds.AddRange(systemStatusIds);

            ListDocumentStatusTransitionResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.DocumentStatus.SetDocumentStatusTransitionsAsync(request).ResponseAsync);

            response.Result.EnsureOk(
                "Изменить переходы статуса не удалось.",
                "Ошибка при изменении переходов статуса");

            return response.Transitions.ToList();
        }

        public async Task<List<StatusTransferItem>> TransferAsync(int fromTypeId, IEnumerable<int> toTypeIds, bool withNames)
        {
            var request = new TransferDocumentStatusesRequest { FromTypeId = fromTypeId, WithNames = withNames };
            request.ToTypeIds.AddRange(toTypeIds);

            TransferDocumentStatusesResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.DocumentStatus.TransferDocumentStatusesAsync(request).ResponseAsync);

            response.Result.EnsureOk(
                "Перенести статусы не удалось.",
                "Ошибка при переносе статусов");

            return response.Items.ToList();
        }
    }
}
