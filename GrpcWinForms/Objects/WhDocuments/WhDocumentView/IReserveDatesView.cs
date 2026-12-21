namespace GrpcWinForms.Objects.WhDocuments.WhDocumentView
{
    /// <summary>
    /// Форма документа с периодом брони (заявка и ордер на бронь — одна запись).
    /// WhDocumentPresenter заполняет и сохраняет даты, если форма реализует этот интерфейс.
    /// </summary>
    public interface IReserveDatesView
    {
        /// <summary>Бронь с (дата).</summary>
        DateTime? ReserveDateFrom { get; set; }

        /// <summary>Бронь по (дата включительно).</summary>
        DateTime? ReserveDateTo { get; set; }
    }
}
