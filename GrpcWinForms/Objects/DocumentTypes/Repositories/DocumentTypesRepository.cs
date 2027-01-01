using Google.Protobuf.WellKnownTypes;
using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.DocumentType;
using GrpcWinForms.GrpcUtils;

namespace GrpcWinForms.Objects.DocumentTypes.Repositories
{
    public class DocumentTypesRepository : IDocumentTypesRepository
    {
        public async Task<List<DocumentType>> GetBranchAsync(string? headCode, IEnumerable<string> fieldPaths)
        {
            var request = new DocumentTypeFilterRequest
            {
                Head = headCode ?? string.Empty,
                FieldMask = new FieldMask()
            };
            request.FieldMask.Paths.AddRange(fieldPaths);

            ListDocumentTypeResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.DocumentType.GetBranchDocumentTypesAsync(request).ResponseAsync);

            response.Result.EnsureOk(
                "Не удалось получить типы документов.",
                "Ошибка при получении типов документов");

            return response.DocumentTypes.ToList();
        }

        public async Task<List<DocumentType>> GetChildsAsync(string? headCode, IEnumerable<string> fieldPaths)
        {
            var request = new DocumentTypeFilterRequest
            {
                Head = headCode ?? string.Empty,
                FieldMask = new FieldMask()
            };
            request.FieldMask.Paths.AddRange(fieldPaths);

            ListDocumentTypeResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.DocumentType.GetChildsDocumentTypesAsync(request).ResponseAsync);

            response.Result.EnsureOk(
                "Не удалось получить типы документов.",
                "Ошибка при получении типов документов");

            return response.DocumentTypes.ToList();
        }


        public async Task<DocumentType> GetAsync(int id)
        {
            var request = new DocumentTypeRequest { Id = id };

            DocumentTypeResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.DocumentType.GetDocumentTypeAsync(request).ResponseAsync);

            response.Result.EnsureOk(
                "Не удалось получить тип документа.",
                "Ошибка при получении типа документа");

            return response.DocumentType ?? throw new Exception("Сервер не вернул тип документа.");
        }

        public async Task<DocumentType> CreateAsync(DocumentType documentType)
        {
            var request = new CreateDocumentTypeRequest { DocumentType = documentType };

            DocumentTypeResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.DocumentType.CreateDocumentTypeAsync(request).ResponseAsync);

            response.Result.EnsureOk(
                "Добавить тип документа не удалось.",
                "Ошибка при создании типа документа");

            return response.DocumentType ?? throw new Exception("Сервер не вернул созданный тип документа.");
        }

        public async Task<DocumentType> UpdateAsync(DocumentType documentType)
        {
            var request = new UpdateDocumentTypeRequest { DocumentType = documentType };

            DocumentTypeResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.DocumentType.UpdateDocumentTypeAsync(request).ResponseAsync);

            response.Result.EnsureOk(
                "Изменить тип документа не удалось.",
                "Ошибка при изменении типа документа");

            return response.DocumentType ?? throw new Exception("Сервер не вернул изменённый тип документа.");
        }

        public async Task<DocumentType> MoveAsync(int id, int newParentId)
        {
            var request = new MoveDocumentTypeRequest { Id = id, NewParentId = newParentId };

            DocumentTypeResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.DocumentType.MoveDocumentTypeAsync(request).ResponseAsync);

            response.Result.EnsureOk(
                "Перенести тип документа не удалось.",
                "Ошибка при переносе типа документа");

            return response.DocumentType ?? throw new Exception("Сервер не вернул перенесённый тип документа.");
        }

        public async Task<List<DocumentType>> SetStateAsync(IEnumerable<int> ids, bool approve, bool value)
        {
            var request = new SetDocumentTypesStateRequest();
            request.Ids.AddRange(ids);
            if (approve) request.Approved = value;
            else request.Checked = value;

            ListDocumentTypeResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.DocumentType.SetDocumentTypesStateAsync(request).ResponseAsync);

            response.Result.EnsureOk(
                "Изменить отметку не удалось.",
                "Ошибка при проверке или утверждении типа документа");

            return response.DocumentTypes.ToList();
        }

        public async Task<List<UndeletedItem>> DeleteAsync(IEnumerable<int> ids)
        {
            var request = new DeleteIdsDocumentTypeRequest();
            request.Ids.AddRange(ids);

            UndeletedIdsDocumentTypeResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.DocumentType.DeleteIdsDocumentTypeAsync(request).ResponseAsync);

            // Частичное удаление — не ошибка вызова: сервер возвращает Ok и список неудалённых с причиной.
            response.Result.EnsureOk(
                "Удалить типы документов не удалось.",
                "Ошибка при удалении типов документов");

            return response.Undeleted.ToList();
        }
    }
}
