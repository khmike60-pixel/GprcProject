using GrpcCommonNet.Library.Common;

namespace GrpcWinForms.Objects.Statuses.Models
{
    /// <summary>Строка формы статусов (StatusControl).</summary>
    public sealed record StatusRow(
        int Id,
        string Code,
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
    /// Логика формы статусов (без UI): строки статусов представления и выбор одного перехода.
    /// Статусы различаются по id: у типа может быть несколько статусов одной категории (code);
    /// категория определяет смысл (DRAFT — черновик, REJECTED — нужна причина).
    ///   * Отмечены статусы, пройденные документом с последнего перехода в черновик (или с создания),
    ///     с датой статуса, аудитом и аббревиатурой того, кто перевёл. Снять их нельзя.
    ///   * Текущий статус (жирный) можно снять, если из него есть переход назад (в статус с меньшим
    ///     порядком): документ возвращается в ближайший такой статус, отметки после него снимаются.
    ///   * Статусы впереди (переходы в статус с большим порядком) доступны: отметка — переход в этот статус.
    ///   * Одна операция — один переход: после выбора остальные статусы недоступны; вернуть отметку —
    ///     отказаться от перехода. Дата и время нового статуса редактируются (по умолчанию — сейчас).
    ///   * Дата черновика всегда равна дате документа и не редактируется (так же ставит её сервер).
    /// </summary>
    public sealed class StatusFormModel
    {
        private readonly List<DocumentStatus> statuses;
        private readonly Dictionary<int, StatusHistoryItem> path = new();
        private readonly HashSet<int> forward;
        private readonly DocumentStatus? back;
        private readonly DateTime? draftDate;        // дата черновика (= дата документа)
        private readonly string userSymbol;
        private readonly Func<DateTime> now;

        public StatusFormModel(DocumentStatusInfo info, string userSymbol, Func<DateTime>? now = null)
        {
            ArgumentNullException.ThrowIfNull(info);
            this.userSymbol = userSymbol ?? string.Empty;
            this.now = now ?? (() => DateTime.Now);

            CurrentId = info.Current?.Id ?? 0;
            CurrentCode = info.Current?.Code ?? string.Empty;
            CurrentDate = info.StatusDate?.ToDateTime().ToLocalTime();

            statuses = info.Statuses.OrderBy(s => s.Order).ToList();
            // Старый сервер (без статусов представления): текущий и доступные
            if (statuses.Count == 0)
            {
                if (info.Current != null) statuses.Add(info.Current);
                statuses.AddRange(info.Transitions.Where(t => t.Id != CurrentId));
                statuses = statuses.OrderBy(s => s.Order).ToList();
            }

            int currentOrder = Order(CurrentId);
            back = info.Transitions.Where(t => Order(t.Id) < currentOrder).OrderByDescending(t => Order(t.Id)).FirstOrDefault();
            forward = info.Transitions.Where(t => Order(t.Id) > currentOrder).Select(t => t.Id).ToHashSet();
            HasDraft = statuses.Any(s => s.Code == "DRAFT");

            // Путь: история с последнего перехода в черновик (или с начала)
            List<StatusHistoryItem> history = info.History.ToList();
            int start = history.FindLastIndex(h => h.To?.Code == "DRAFT");
            draftDate = start < 0 ? null : history[start].StatusDate?.ToDateTime().ToLocalTime();
            foreach (StatusHistoryItem h in history.Skip(Math.Max(start, 0)))
                if (h.To != null) path[h.To.Id] = h;
        }

        /// <summary>Текущий статус документа (id).</summary>
        public int CurrentId { get; }

        /// <summary>Категория текущего статуса.</summary>
        public string CurrentCode { get; }
        public DateTime? CurrentDate { get; }

        /// <summary>В представлении есть черновик (заявка); нет — ордер.</summary>
        private bool HasDraft { get; }

        /// <summary>Выбранный переход (id нового статуса); null — не выбран.</summary>
        public int? Selected { get; private set; }

        /// <summary>Выбран возврат назад (снята отметка текущего статуса).</summary>
        public bool IsBack => Selected != null && Selected == back?.Id;

        /// <summary>Дата нового статуса (по умолчанию — момент выбора).</summary>
        public DateTime SelectedDate { get; private set; }

        public string SelectedName => NameOf(Selected);

        /// <summary>Выбран переход в окончательный статус (из него переходов нет) — нужно подтверждение.</summary>
        public bool SelectedIsFinal => Selected != null && !IsBack
            && statuses.FirstOrDefault(s => s.Id == Selected)?.IsFinal == true;

        /// <summary>Для выбранного перехода нужна причина (категория «Отклонён»).</summary>
        public bool ReasonRequired => Selected != null && statuses.FirstOrDefault(s => s.Id == Selected)?.Code == "REJECTED";

        /// <summary>Подсказка под статусами.</summary>
        public string Hint
        {
            get
            {
                if (IsBack) return $"Документ вернётся в статус «{SelectedName}».";
                if (Selected != null) return $"Документ перейдёт в статус «{SelectedName}».";
                if (back == null && CurrentCode != "DRAFT")
                    return HasDraft ? "Из этого статуса документ назад не возвращается." : "Вернуть документ можно в заявке.";
                return string.Empty;
            }
        }

        /// <summary>
        /// Дата и время из редактора — как введены. Редактор показывает минуты, поэтому правка в пределах
        /// той же минуты не меняет дату, а минута текущего статуса означает его точное время.
        /// Выбран другой день без времени (0:00 — из календаря) — остаётся прежнее время, но не раньше
        /// текущего статуса и не позже текущего момента; 0:00 можно указать следующей правкой.
        /// </summary>
        public void SetSelectedDate(DateTime date)
        {
            if (SelectedIsDraft) return;
            if (Minute(date) == Minute(SelectedDate)) return;

            if (date.TimeOfDay == TimeSpan.Zero && date.Date != SelectedDate.Date)
            {
                DateTime moment = now();
                DateTime value = date.Date + SelectedDate.TimeOfDay;
                if (value > moment && date.Date == moment.Date) value = moment;
                if (CurrentDate.HasValue && value < CurrentDate.Value && date.Date == CurrentDate.Value.Date) value = CurrentDate.Value;
                SelectedDate = value;
                return;
            }
            SelectedDate = CurrentDate.HasValue && Minute(date) == Minute(CurrentDate.Value) ? CurrentDate.Value : date;
        }

        private static DateTime Minute(DateTime value) => value.Date.AddMinutes(Math.Floor(value.TimeOfDay.TotalMinutes));

        /// <summary>Отметка или снятие флажка статуса.</summary>
        public void Toggle(int statusId, bool isChecked)
        {
            if (statusId == CurrentId)
            {
                if (!isChecked && Selected == null && back != null) Select(back.Id);     // возврат назад
                else if (isChecked && IsBack) Selected = null;                            // отказ от возврата
                return;
            }
            if (isChecked && Selected == null && forward.Contains(statusId)) Select(statusId);  // переход вперёд
            else if (!isChecked && Selected == statusId && !IsBack) Selected = null;             // отказ от перехода
        }

        private void Select(int statusId)
        {
            Selected = statusId;
            SelectedDate = SelectedIsDraft && draftDate.HasValue ? draftDate.Value : now();
        }

        /// <summary>Выбран черновик: его дата — дата документа.</summary>
        private bool SelectedIsDraft => Selected != null && statuses.FirstOrDefault(s => s.Id == Selected)?.Code == "DRAFT";

        /// <summary>Проверка перед записью; null — можно записывать.</summary>
        public string? Validate(string reason)
        {
            if (Selected == null) return "Отметьте новый статус документа или снимите отметку текущего.";
            if (SelectedIsDraft) return null;
            if (SelectedDate > now()) return "Дата статуса не может быть позже текущего момента.";
            if (CurrentDate.HasValue && SelectedDate < CurrentDate.Value)
                return CurrentCode == "DRAFT"
                    ? $"Дата статуса не может быть раньше даты документа ({CurrentDate:dd.MM.yyyy})."
                    : $"Дата статуса не может быть раньше даты текущего статуса ({CurrentDate:dd.MM.yyyy HH:mm}).";
            if (ReasonRequired && string.IsNullOrWhiteSpace(reason)) return "Укажите причину отклонения.";
            return null;
        }

        public IReadOnlyList<StatusRow> Rows() => statuses.Select(s =>
        {
            path.TryGetValue(s.Id, out StatusHistoryItem? h);
            bool isCurrent = s.Id == CurrentId;
            bool isTarget = Selected == s.Id;

            bool isChecked;
            bool enabled;
            if (Selected == null)
            {
                isChecked = h != null;
                enabled = (isCurrent && back != null) || forward.Contains(s.Id);
            }
            else if (IsBack)
            {
                // Возврат: отмечено до статуса возврата включительно
                isChecked = isTarget || (h != null && s.Order <= Order(Selected));
                enabled = isCurrent;
            }
            else
            {
                isChecked = h != null || isTarget;
                enabled = isTarget;
            }

            bool showHistory = h != null && isChecked && !isTarget;
            string hint = h == null ? string.Empty
                : $"Перевёл: {h.Audit?.CreateBy} {h.Audit?.CreateAt?.ToDateTime().ToLocalTime():dd.MM.yyyy HH:mm}"
                  + (h.IsSystem ? " (система)" : string.Empty)
                  + (string.IsNullOrWhiteSpace(h.Reason) ? string.Empty : "\nПричина: " + h.Reason);
            if (isCurrent && Selected == null && back == null && CurrentCode != "DRAFT")
                hint = (hint.Length > 0 ? hint + "\n" : string.Empty) + Hint;

            return new StatusRow(
                s.Id,
                s.Code,
                s.Name,
                isCurrent,
                isChecked,
                enabled,
                isTarget ? userSymbol : showHistory ? h!.Audit?.CreateBy ?? string.Empty : string.Empty,
                isTarget ? SelectedDate : showHistory ? h!.StatusDate?.ToDateTime().ToLocalTime() : null,
                isTarget && s.Code != "DRAFT",
                showHistory ? h!.Audit?.CreateAt?.ToDateTime().ToLocalTime() : null,
                hint);
        }).ToList();

        private int Order(int? statusId) => statuses.FirstOrDefault(s => s.Id == statusId)?.Order ?? 0;

        private string NameOf(int? statusId) => statuses.FirstOrDefault(s => s.Id == statusId)?.Name ?? string.Empty;
    }
}
