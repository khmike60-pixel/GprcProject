using GrpcCommonNet.Library.Common;

namespace GrpcWinForms.Objects.DocumentTypes.Presenters
{
    /// <summary>
    /// Замечания по схеме переходов типа документа.
    /// Начальный статус документа — DRAFT; статус без переходов — финальный.
    /// </summary>
    public static class StatusTransitionRules
    {
        public const string InitialCode = "DRAFT";

        public static string Describe(IList<DocumentStatus> statuses, IList<DocumentStatusTransition> transitions)
        {
            var lines = new List<string>();
            var ordered = statuses.OrderBy(s => s.Order).ToList();

            if (!ordered.Any(s => s.Code == InitialCode))
                lines.Add("Нет начального статуса DRAFT: документ этого типа создать не получится.");

            var withExit = new HashSet<int>(transitions.Select(t => t.FromStatusId));
            var withEntry = new HashSet<int>(transitions.Select(t => t.ToStatusId));

            var finals = ordered.Where(s => !withExit.Contains(s.Id)).Select(s => s.Name).ToList();
            if (finals.Count > 0)
                lines.Add("Финальные (переходов из них нет): " + string.Join(", ", finals) + ".");

            var unreachable = ordered.Where(s => s.Code != InitialCode && !withEntry.Contains(s.Id)).Select(s => s.Name).ToList();
            if (unreachable.Count > 0)
                lines.Add("Недостижимые (в них нельзя перейти): " + string.Join(", ", unreachable) + ".");

            return lines.Count == 0 ? "Замечаний нет." : string.Join(Environment.NewLine, lines);
        }
    }
}
