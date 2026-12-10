namespace GrpcWinForms.Objects.DocumentTypes.Views
{
    /// <summary>Пользователь изменил переходы из статуса: новый полный список статусов, в которые можно перейти.</summary>
    public class TransitionsChangedEventArgs : EventArgs
    {
        public int FromStatusId { get; }

        /// <summary>Пустой список — переходов нет, статус финальный.</summary>
        public IReadOnlyList<int> ToStatusIds { get; }

        public TransitionsChangedEventArgs(int fromStatusId, IEnumerable<int> toStatusIds)
        {
            FromStatusId = fromStatusId;
            ToStatusIds = toStatusIds.Distinct().ToList();
        }
    }
}
