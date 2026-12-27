using Google.Protobuf.WellKnownTypes;
using GrpcCommonNet.Library.Common;
using GrpcWinForms.Objects.Statuses.Models;
using GrpcWinForms.Objects.WhDocuments.Models;
using GrpcWinForms.Objects.WhDocuments.Repositories;

namespace GrpcWinForms.Objects.Statuses.Sources
{
    /// <summary>
    /// Статус складского документа в представлении viewTypeId (ордер-представление или тип документа).
    /// После перехода документ перечитывается и рассылается событие Updated (WhDocumentEventService);
    /// связанные документы (перемещение: отгрузка ↔ приемка) — событием Created: список добавляет
    /// новый документ или заменяет существующий.
    /// </summary>
    public sealed class WhDocumentStatusSource : IStatusSource
    {
        private readonly WhDocument document;
        private readonly int viewTypeId;

        /// <param name="document">Документ.</param>
        /// <param name="viewTypeId">Представление, из формы или списка которого меняется статус; 0 — тип документа.</param>
        public WhDocumentStatusSource(WhDocument document, int viewTypeId = 0)
        {
            this.document = document ?? throw new ArgumentNullException(nameof(document));
            this.viewTypeId = viewTypeId;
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

        public Task<DocumentStatusInfo> LoadAsync() => WhDocumentsRepository.GetStatusAsync(document.Id, viewTypeId);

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
