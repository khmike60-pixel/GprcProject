namespace GrpcWinForms.Objects.Statuses.Models
{
    /// <summary>Статус документа с его отметкой (как пришёл с сервера).</summary>
    public sealed record StatusInfo(
        int Id,
        int ParentId,                // 0 — корень дерева (DRAFT)
        string Name,
        int Order,
        DateTime? Date,              // дата вступления в силу; null — статус не установлен
        string? CreatedBy,           // кто перевёл в статус
        DateTime? CreatedAt,         // когда перевёл (запись в БД)
        string? UpdatedBy,           // кто последний раз менял дату
        DateTime? UpdatedAt,
        bool IsCurrent);

    /// <summary>Шаг смены статуса: перевод в статус StatusId (= текущий — изменение даты).</summary>
    public sealed record StatusStepItem(int StatusId, DateTime? Date);

    /// <summary>Что показывает StatusControl для одного статуса.</summary>
    public sealed record StatusRow(
        int Id,
        string Name,
        bool IsCurrent,
        bool Checked,
        bool CheckEnabled,
        string CheckText,
        DateTime? Date,
        bool DateEditable,
        DateTime? AuditDate,
        string AuditHint);

    /// <summary>
    /// Логика формы статусов (без UI и без proto — проверяется отдельно).
    ///
    /// Правила:
    ///   * Установлены ровно статусы пути по дереву (ParentId) от корня до текущего.
    ///   * Любое действие — перевод в новый текущий статус S:
    ///       отметка T — S = T (неотмеченные предки T отмечаются той же датой);
    ///       снятие X — S = родитель X; отметки вне пути до S очищаются.
    ///     Разрешено, если есть переход из текущего статуса в S.
    ///   * Отметку, поставленную в этом сеансе, можно снять всегда: это отмена шагов
    ///     с того, которым она поставлена (снимаются и все отметки после неё).
    ///   * Дату можно менять только у текущего статуса (пока нет следующего):
    ///     не позже текущего момента и не раньше даты родителя.
    ///
    /// Состояние — сохранённые отметки плюс шаги сеанса (Steps); каждый раз пересчитывается
    /// повтором шагов, как это сделает сервер (WhDoc_SetStatuses).
    /// </summary>
    public sealed class StatusEditModel
    {
        private readonly List<StatusInfo> statuses;
        private readonly Dictionary<int, StatusInfo> byId;
        private readonly HashSet<(int From, int To)> transitions;
        private readonly string userSymbol;
        private readonly Func<DateTime> now;
        private readonly List<StatusStepItem> steps = new();

        // Состояние после повтора шагов
        private Dictionary<int, DateTime?> dates = new();
        private HashSet<int> newMarks = new();          // отмечены в этом сеансе
        private HashSet<int> dateChanged = new();       // сохранённая отметка, дата изменена в сеансе
        private Dictionary<int, int> markStep = new();  // статус → индекс шага, которым он отмечен
        private int current;

        public StatusEditModel(IEnumerable<StatusInfo> statuses, IEnumerable<(int From, int To)> transitions,
            string userSymbol, Func<DateTime>? now = null)
        {
            this.statuses = statuses.OrderBy(s => s.Order).ToList();
            byId = this.statuses.ToDictionary(s => s.Id);
            this.transitions = transitions.ToHashSet();
            this.userSymbol = userSymbol ?? string.Empty;
            this.now = now ?? (() => DateTime.Now);
            SavedCurrentId = this.statuses.FirstOrDefault(s => s.IsCurrent)?.Id ?? 0;
            Replay();
        }

        /// <summary>Текущий статус на момент загрузки (для проверки на сервере).</summary>
        public int SavedCurrentId { get; }

        /// <summary>Текущий статус с учётом шагов сеанса.</summary>
        public int CurrentId => current;

        /// <summary>Шаги сеанса по порядку (для записи на сервер).</summary>
        public IReadOnlyList<StatusStepItem> Steps => steps;

        public bool HasChanges => steps.Count > 0;

        #region Состояние для формы

        public IReadOnlyList<StatusRow> Rows() => statuses.Select(s =>
        {
            bool marked = IsMarked(s.Id);
            bool isNew = newMarks.Contains(s.Id);
            bool saved = marked && !isNew;
            string checkText = !marked ? string.Empty
                : isNew || dateChanged.Contains(s.Id) ? userSymbol
                : s.CreatedBy ?? string.Empty;
            return new StatusRow(
                s.Id,
                s.Name,
                s.Id == current,
                marked,
                marked ? CanUncheck(s.Id) : CanCheck(s.Id),
                checkText,
                dates[s.Id],
                CanEditDate(s.Id),
                saved ? s.CreatedAt : null,
                saved ? AuditHint(s) : string.Empty);
        }).ToList();

        private static string AuditHint(StatusInfo s)
        {
            string text = $"Переведён в статус: {s.CreatedAt:dd.MM.yyyy HH:mm} {s.CreatedBy}".TrimEnd();
            if (s.UpdatedAt != null)
                text += $"\nДата изменена: {s.UpdatedAt:dd.MM.yyyy HH:mm} {s.UpdatedBy}".TrimEnd();
            return text;
        }

        public bool IsMarked(int id) => dates.TryGetValue(id, out var d) && d != null;

        public bool CanCheck(int id) => !IsMarked(id) && transitions.Contains((current, id));

        public bool CanUncheck(int id)
        {
            if (!IsMarked(id) || !byId.TryGetValue(id, out var s) || s.ParentId == 0) return false;
            return newMarks.Contains(id) || transitions.Contains((current, s.ParentId));
        }

        public bool CanEditDate(int id) => id == current && IsMarked(id);

        #endregion

        #region Действия

        /// <summary>Отметка или снятие отметки. Возвращает текст ошибки или null.</summary>
        public string? Toggle(int id, bool check)
        {
            if (!byId.TryGetValue(id, out var s)) return "Статус не найден";

            if (check)
            {
                if (!CanCheck(id)) return $"Перевод в статус «{s.Name}» из текущего статуса не разрешён";
                DateTime date = now();
                DateTime? parentDate = DateOf(current);
                if (parentDate != null && date < parentDate) date = parentDate.Value;
                steps.Add(new StatusStepItem(id, date));
                Replay();
                return null;
            }

            if (!CanUncheck(id)) return $"Снять статус «{s.Name}» нельзя";
            if (newMarks.Contains(id) && markStep.TryGetValue(id, out int k))
                steps.RemoveRange(k, steps.Count - k);       // отмена шагов сеанса с того, которым поставлена отметка
            else
                steps.Add(new StatusStepItem(s.ParentId, null));
            Replay();
            return null;
        }

        /// <summary>Новая дата текущего статуса. Возвращает текст ошибки или null.</summary>
        public string? SetDate(int id, DateTime date)
        {
            if (!CanEditDate(id)) return "Дату можно менять только у текущего статуса";
            var s = byId[id];

            DateTime nowValue = now();
            if (date > nowValue)
            {
                if (date.Date != nowValue.Date)
                    return $"Дата статуса «{s.Name}» не может быть позже текущего момента";
                date = nowValue;
            }

            DateTime? parentDate = DateOf(s.ParentId);
            if (parentDate != null && date < parentDate)
            {
                if (date.Date != parentDate.Value.Date)
                    return $"Дата статуса «{s.Name}» не может быть раньше даты предыдущего статуса ({parentDate:dd.MM.yyyy HH:mm})";
                date = parentDate.Value;
            }

            if (dates[id] == date) return null;

            int last = steps.Count - 1;
            if (last >= 0 && steps[last].StatusId == id && steps[last].Date != null)
                // последний шаг поставил этот статус (или уже менял его дату) — меняем дату в нём
                steps[last] = steps[last] with { Date = date };
            else
                steps.Add(new StatusStepItem(id, date));

            // дата вернулась к прежней — шаг изменения даты не нужен
            last = steps.Count - 1;
            if (IsDateStep(last))
            {
                Replay(last);
                if (dates[id] == date) steps.RemoveAt(last);
            }

            Replay();
            return null;
        }

        #endregion

        #region Повтор шагов

        private DateTime? DateOf(int id) => id != 0 && dates.TryGetValue(id, out var d) ? d : null;

        /// <summary>Шаг с индексом i — изменение даты (статус шага уже текущий перед ним).</summary>
        private bool IsDateStep(int i)
        {
            int cur = SavedCurrentId;
            for (int j = 0; j < i; j++) cur = steps[j].StatusId;
            return steps[i].StatusId == cur;
        }

        private void Replay() => Replay(steps.Count);

        /// <summary>Состояние после первых count шагов.</summary>
        private void Replay(int count)
        {
            dates = statuses.ToDictionary(s => s.Id, s => s.Date);
            newMarks = new HashSet<int>();
            dateChanged = new HashSet<int>();
            markStep = new Dictionary<int, int>();
            current = SavedCurrentId;

            for (int i = 0; i < count; i++)
            {
                var step = steps[i];
                if (step.StatusId == current)
                {
                    // изменение даты текущего статуса
                    dates[current] = step.Date;
                    if (!newMarks.Contains(current)) dateChanged.Add(current);
                    continue;
                }

                var path = PathTo(step.StatusId);
                if (!IsMarked(step.StatusId))
                {
                    foreach (int p in path)
                    {
                        if (IsMarked(p)) continue;
                        dates[p] = step.Date;
                        newMarks.Add(p);
                        markStep[p] = i;
                    }
                }

                foreach (var s in statuses)
                {
                    if (path.Contains(s.Id)) continue;
                    dates[s.Id] = null;
                    newMarks.Remove(s.Id);
                    dateChanged.Remove(s.Id);
                    markStep.Remove(s.Id);
                }
                current = step.StatusId;
            }
        }

        /// <summary>Статус и все его предки.</summary>
        private HashSet<int> PathTo(int id)
        {
            var path = new HashSet<int>();
            while (id != 0 && byId.TryGetValue(id, out var s) && path.Add(id))
                id = s.ParentId;
            return path;
        }

        #endregion
    }
}
