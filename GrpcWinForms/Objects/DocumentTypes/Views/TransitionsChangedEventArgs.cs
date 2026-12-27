namespace GrpcWinForms.Objects.DocumentTypes.Views
{
    /// <summary>
    /// Пользователь изменил переходы из статуса: новый полный список статусов, в которые можно перейти.
    /// SystemStatusIds — какие из них выполняет только система; null — признаки прежние
    /// (остаются у переходов, которые были системными).
    /// </summary>
    public class TransitionsChangedEventArgs : EventArgs
    {
        public int FromStatusId { get; }

        /// <summary>Пустой список — из статуса в этой форме переходов нет.</summary>
        public IReadOnlyList<int> ToStatusIds { get; }

        /// <summary>Системные переходы (подмножество ToStatusIds); null — не менялись.</summary>
        public IReadOnlyList<int>? SystemStatusIds { get; }

        public TransitionsChangedEventArgs(int fromStatusId, IEnumerable<int> toStatusIds, IEnumerable<int>? systemStatusIds = null)
        {
            FromStatusId = fromStatusId;
            ToStatusIds = toStatusIds.Distinct().ToList();
            SystemStatusIds = systemStatusIds?.Distinct().Where(ToStatusIds.Contains).ToList();
        }

        /// <summary>
        /// Системные переходы для записи: заданные явно или прежние системные переходы
        /// (из current), которые остаются в новом списке.
        /// </summary>
        public List<int> SystemIdsToSave(IEnumerable<GrpcCommonNet.Library.Common.DocumentStatusTransition> current) =>
            SystemStatusIds?.ToList()
            ?? current.Where(t => t.FromStatusId == FromStatusId && t.IsSystem && ToStatusIds.Contains(t.ToStatusId))
                      .Select(t => t.ToStatusId).ToList();
    }
}
