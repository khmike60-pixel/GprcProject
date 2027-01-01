namespace GrpcWinForms.Objects.DocumentTypes.Models
{
    /// <summary>Куда переносить статусы (Id типов) и переносить ли их названия.</summary>
    public sealed record StatusTransferChoice(IReadOnlyList<int> TypeIds, bool WithNames);
}
