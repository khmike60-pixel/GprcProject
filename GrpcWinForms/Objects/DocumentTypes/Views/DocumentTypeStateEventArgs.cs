namespace GrpcWinForms.Objects.DocumentTypes.Views
{
    /// <summary>Запрос на отметку типов: Approve — «Утвердить», иначе «Проверить»; Value = false — снять.</summary>
    public class DocumentTypeStateEventArgs : EventArgs
    {
        public bool Approve { get; }
        public bool Value { get; }

        public DocumentTypeStateEventArgs(bool approve, bool value)
        {
            Approve = approve;
            Value = value;
        }
    }
}
