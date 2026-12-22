namespace GrpcWinForms.Objects.WhDocuments.WhDocumentView
{
    /// <summary>
    /// Форма документа с блоком сумм. Пока показывается только сумма по документу —
    /// итог колонки «Сумма с НДС» строк; WhDocumentPresenter обновляет её при каждом показе строк.
    /// </summary>
    public interface IDocumentSumView
    {
        decimal DocumentSum { set; }
    }
}
