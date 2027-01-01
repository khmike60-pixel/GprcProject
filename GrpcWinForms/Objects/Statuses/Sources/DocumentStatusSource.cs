using Google.Protobuf.WellKnownTypes;
using GrpcCommonNet.Library.Common;
using GrpcWinForms.Controls.PermissionManager;
using GrpcWinForms.GrpcUtils;
using GrpcWinForms.Objects.Statuses.Models;

namespace GrpcWinForms.Objects.Statuses.Sources
{
    /// <summary>
    /// Статус любого документа реестра (контракт и т.д.) через общие методы сервиса статусов
    /// (DocumentStatusServices: GetDocumentStatusInfo / SetDocumentStatus). Складской документ —
    /// WhDocumentStatusSource (там ещё рассылка событий об изменении связанных документов).
    /// После перехода вызывается changed (перечитать документ, обновить списки).
    /// </summary>
    public sealed class DocumentStatusSource : IStatusSource
    {
        private readonly int documentId;
        private readonly int viewTypeId;
        private readonly string typeCode;
        private readonly Func<DocumentStatusInfo, Task>? changed;

        /// <param name="documentId">Документ (id в реестре).</param>
        /// <param name="documentKind">Вид документа для заголовка: «Контракт».</param>
        /// <param name="documentNumberDate">Номер и дата: «12 от 01.02.2026».</param>
        /// <param name="viewTypeId">Представление, из формы которого меняется статус; 0 — тип документа.</param>
        /// <param name="typeCode">Код типа документа: переходы ограничиваются правами на него; пусто — без ограничений.</param>
        /// <param name="changed">Вызывается после успешного перехода.</param>
        public DocumentStatusSource(int documentId, string documentKind, string documentNumberDate,
            int viewTypeId = 0, string? typeCode = null, Func<DocumentStatusInfo, Task>? changed = null)
        {
            this.documentId = documentId;
            this.viewTypeId = viewTypeId;
            this.typeCode = typeCode ?? string.Empty;
            this.changed = changed;
            DocumentKind = string.IsNullOrWhiteSpace(documentKind) ? "Документ" : documentKind;
            DocumentNumberDate = documentNumberDate ?? string.Empty;
        }

        public string DocumentKind { get; }

        public string DocumentNumberDate { get; }

        public async Task<DocumentStatusInfo> LoadAsync()
        {
            var request = new DocumentStatusRequest { DocumentId = documentId, ViewTypeId = viewTypeId };
            DocumentStatusInfoResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.DocumentStatus.GetDocumentStatusInfoAsync(request).ResponseAsync);
            response.Result.EnsureOk("Не удалось получить статус документа.", "Ошибка при получении статуса документа");
            DocumentStatusInfo info = response.Info;
            if (typeCode.Length == 0) return info;

            // Переходы, на которые у пользователя нет права, в форме недоступны
            DocumentRights rights = await Rights.OfTypeAsync(typeCode);
            List<DocumentStatus> closed = info.Transitions.Where(t => !rights.Can(t.Code)).ToList();
            foreach (DocumentStatus status in closed) info.Transitions.Remove(status);
            RightsHint = closed.Count == 0
                ? string.Empty
                : "Нет права на переход: " + string.Join(", ", closed.Select(s => $"«{s.Name}»")) + ".";
            return info;
        }

        public string RightsHint { get; private set; } = string.Empty;

        public async Task<DocumentStatusInfo> SetAsync(int expectedStatusId, int toStatusId, DateTime date, string reason)
        {
            var request = new SetStatusRequest
            {
                DocumentId = documentId,
                ViewTypeId = viewTypeId,
                ExpectedStatusId = expectedStatusId,
                ToStatusId = toStatusId,
                StatusDate = Timestamp.FromDateTime(DateTime.SpecifyKind(date, DateTimeKind.Local).ToUniversalTime()),
                Reason = reason ?? string.Empty
            };
            DocumentStatusInfoResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.DocumentStatus.SetDocumentStatusAsync(request).ResponseAsync);
            response.Result.EnsureOk("Изменить статус документа не удалось.", "Ошибка при смене статуса документа");

            if (changed != null)
                await changed(response.Info);
            return response.Info;
        }

        /// <summary>
        /// Откат последнего перехода статуса (Doc_RevertStatus). expectedStatusId — статус, который видел
        /// пользователь. Документ после отката перечитывает вызывающий.
        /// </summary>
        public static async Task RevertAsync(int documentId, int expectedStatusId)
        {
            var request = new RevertStatusRequest { DocumentId = documentId, ExpectedStatusId = expectedStatusId };
            RevertStatusResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.DocumentStatus.RevertDocumentStatusAsync(request).ResponseAsync);
            response.Result.EnsureOk("Откатить статус документа не удалось.", "Ошибка при откате статуса документа");
        }
    }
}
