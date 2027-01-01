using GrpcWinForms.Controls.PermissionManager;
using Google.Protobuf.WellKnownTypes;
using GrpcCommonNet.Library.Common;
using GrpcWinForms.Objects.Statuses.Models;
using GrpcWinForms.Objects.WhDocuments.Models;
using GrpcWinForms.Objects.WhDocuments.Repositories;
using GrpcWinForms.Objects.WhStock.Models;

namespace GrpcWinForms.Objects.Statuses.Sources
{
    /// <summary>
    /// Статус складского документа в представлении viewTypeId (ордер-представление или тип документа).
    /// После перехода документ перечитывается и рассылается событие Updated (WhDocumentEventService);
    /// связанные документы (перемещение: отгрузка ↔ приемка) — событием Created: список добавляет
    /// новый документ или заменяет существующий.
    /// Если переход изменил остатки или бронь — событие WhStockEventService.
    /// </summary>
    public sealed class WhDocumentStatusSource : IStatusSource
    {
        private readonly WhDocument document;
        private readonly int viewTypeId;
        private string fromCode;             // категория статуса до перехода

        /// <param name="document">Документ.</param>
        /// <param name="viewTypeId">Представление, из формы или списка которого меняется статус; 0 — тип документа.</param>
        public WhDocumentStatusSource(WhDocument document, int viewTypeId = 0)
        {
            this.document = document ?? throw new ArgumentNullException(nameof(document));
            this.viewTypeId = viewTypeId;
            fromCode = document.Status?.Code ?? string.Empty;
        }

        public string DocumentKind
        {
            get
            {
                string? name = document.View?.Name;
                if (string.IsNullOrWhiteSpace(name)) name = document.Type?.Name;
                return string.IsNullOrWhiteSpace(name) ? "Документ" : name;
            }
        }

        public string DocumentNumberDate
        {
            get
            {
                string number = string.IsNullOrWhiteSpace(document.Number) ? $"№ {document.Id}" : document.Number;
                return document.Date == null
                    ? number
                    : $"{number} от {document.Date.ToDateTime().ToLocalTime():dd.MM.yyyy}";
            }
        }

        public async Task<DocumentStatusInfo> LoadAsync()
        {
            DocumentStatusInfo info = await WhDocumentsRepository.GetStatusAsync(document.Id, viewTypeId);
            fromCode = info.Current?.Code ?? fromCode;

            // Переходы, на которые у пользователя нет права, в форме недоступны
            DocumentRights rights = await Rights.OfDocumentAsync(document);
            List<DocumentStatus> closed = info.Transitions.Where(t => !rights.Can(t.Code)).ToList();
            foreach (DocumentStatus status in closed) info.Transitions.Remove(status);
            RightsHint = closed.Count == 0
                ? string.Empty
                : "Нет права на переход: " + string.Join(", ", closed.Select(s => $"«{s.Name}»")) + ".";
            return info;
        }

        public string RightsHint { get; private set; } = string.Empty;

        /// <summary>Нехватка товара, чужая бронь, место хранения не указано (проверяет сервер).</summary>
        public async Task<IReadOnlyList<StatusRemark>> CheckAsync(int toStatusId, DateTime date) =>
            (await WhDocumentsRepository.CheckStatusAsync(document.Id, toStatusId, date))
                .Select(i => new StatusRemark(i.IsError, i.Message)).ToList();

        public async Task<DocumentStatusInfo> SetAsync(int expectedStatusId, int toStatusId, DateTime date, string reason)
        {
            var request = new SetStatusRequest
            {
                DocumentId = document.Id,
                ViewTypeId = viewTypeId,
                ExpectedStatusId = expectedStatusId,
                ToStatusId = toStatusId,
                StatusDate = Timestamp.FromDateTime(DateTime.SpecifyKind(date, DateTimeKind.Local).ToUniversalTime()),
                Reason = reason ?? string.Empty
            };
            DocumentStatusInfo info = await WhDocumentsRepository.SetStatusAsync(request);

            // Остатки и бронь меняет переход в «Исполнен» или из него, а у перемещения между складами —
            // и подтверждение: тогда есть связанный документ. Лишнее событие только обновит форму остатков.
            if (fromCode == "EXECUTED" || info.Current?.Code == "EXECUTED" || info.LinkedDocumentIds.Count > 0)
                WhStockEventService.Instance.RaiseWhStockChanged(document.Id);

            WhDocument saved = await WhDocumentsRepository.GetAsync(document.Id);
            WhDocumentEventService.Instance.RaiseWhDocumentChanged(saved, WhDocumentChangeType.Updated);

            foreach (int linkedId in info.LinkedDocumentIds.Distinct())
            {
                if (linkedId == document.Id) continue;
                WhDocument linked = await WhDocumentsRepository.GetAsync(linkedId);
                WhDocumentEventService.Instance.RaiseWhDocumentChanged(linked, WhDocumentChangeType.Created);
            }
            return info;
        }
    }
}
