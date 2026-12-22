namespace GrpcWinForms.Objects.WhDocuments.WhDocumentView
{
    /// <summary>
    /// Форма документа с полем «Комментарий» (WhDocument.comment).
    /// WhDocumentPresenter заполняет и сохраняет комментарий, если форма реализует этот интерфейс.
    /// </summary>
    public interface ICommentView
    {
        string Comment { get; set; }

        /// <summary>Только просмотр: шапку можно менять только в черновике (в ордере комментарий не правится).</summary>
        bool CommentReadOnly { set; }
    }
}
