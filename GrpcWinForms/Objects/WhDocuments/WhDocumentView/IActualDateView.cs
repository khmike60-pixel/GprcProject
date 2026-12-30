namespace GrpcWinForms.Objects.WhDocuments.WhDocumentView
{
    /// <summary>
    /// Форма ордера, в которой OperationDate — фактическая дата исполнения (ордера на отгрузку и на
    /// поступление), а не плановая дата заявки. Это дата складских операций документа.
    /// </summary>
    public interface IActualDateView
    {
        /// <summary>Дату можно указать у подтверждённого документа, до исполнения.</summary>
        bool ActualDateReadOnly { set; }
    }
}
