using GrpcCommonNet.Library.Common;
using GrpcWinForms.Objects.Statuses.Models;
using GrpcWinForms.Objects.WhDocuments.Models;
using GrpcWinForms.Objects.WhDocuments.Repositories;

namespace GrpcWinForms.Objects.Statuses.Sources
{
    /// <summary>
    /// Статусы складского документа для формы статусов.
    /// После записи документ перечитывается и рассылается событие Updated (WhDocumentEventService):
    /// список и открытая форма документа переизображают его. Связанные документы, которые могли
    /// измениться или появиться по правилам статусов (ордер по заявке, заявка по ордеру),
    /// рассылаются событием Created: список добавляет новый или заменяет существующий.
    /// </summary>
    public sealed class WhDocumentStatusSource : IStatusSource
    {
        private readonly WhDocument document;

        public WhDocumentStatusSource(WhDocument document)
        {
            this.document = document ?? throw new ArgumentNullException(nameof(document));
        }

        public string DocumentKind => string.IsNullOrWhiteSpace(document.Type?.Name) ? "Документ" : document.Type.Name;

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

        public Task<DocumentStatusMarks> LoadAsync() => WhDocumentsRepository.GetStatusMarksAsync(document.Id);

        public async Task<DocumentStatusMarks> SaveAsync(int expectedStatusId, IReadOnlyList<StatusStep> steps)
        {
            DocumentStatusMarks marks = await WhDocumentsRepository.SetStatusesAsync(document.Id, expectedStatusId, steps);

            WhDocument saved = await WhDocumentsRepository.GetAsync(document.Id);
            WhDocumentEventService.Instance.RaiseWhDocumentChanged(saved, WhDocumentChangeType.Updated);

            foreach (int linkedId in marks.LinkedDocumentIds.Distinct())
            {
                if (linkedId == document.Id) continue;
                WhDocument linked = await WhDocumentsRepository.GetAsync(linkedId);
                WhDocumentEventService.Instance.RaiseWhDocumentChanged(linked, WhDocumentChangeType.Created);
            }
            return marks;
        }
    }
}
