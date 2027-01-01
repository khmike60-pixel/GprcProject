namespace GrpcWinForms.Objects.WhDocuments.WhDocumentView
{
    /// <summary>
    /// Форма документа со сроком брони (заявка и ордер на бронь — одна запись). Срок задают в заявке,
    /// период от даты бронирования ставит сервер. WhDocumentPresenter заполняет и сохраняет срок,
    /// если форма реализует этот интерфейс.
    /// </summary>
    public interface IReserveDatesView
    {
        /// <summary>Срок брони, дней; 0 — не указан.</summary>
        int ReserveDays { get; set; }

        /// <summary>Период брони (даты включительно); null — товар ещё не забронирован.</summary>
        void ShowReservePeriod(DateTime? from, DateTime? to);
    }
}
