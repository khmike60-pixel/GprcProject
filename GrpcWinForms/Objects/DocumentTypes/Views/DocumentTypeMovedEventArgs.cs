namespace GrpcWinForms.Objects.DocumentTypes.Views
{
    /// <summary>Узел дерева перенесён пользователем в гриде.</summary>
    public class DocumentTypeMovedEventArgs : EventArgs
    {
        public int Id { get; }

        /// <summary>0 — перенос в корень.</summary>
        public int NewParentId { get; }

        public DocumentTypeMovedEventArgs(int id, int newParentId)
        {
            Id = id;
            NewParentId = newParentId;
        }
    }
}
