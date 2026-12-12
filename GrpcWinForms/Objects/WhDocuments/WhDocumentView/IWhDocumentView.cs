using GrpcCommonNet.Library.Common;

namespace GrpcWinForms.Objects.WhDocuments.WhDocumentView
{
    /// <summary>
    /// Форма складского документа. Какую форму открыть, решает WhDocumentFormFactory
    /// по полю «Форма» типа документа (DocumentType.Form).
    /// </summary>
    public interface IWhDocumentView
    {
        /// <summary>Документ (форма работает с копией). После OK содержит введённые значения.</summary>
        WhDocument Document { get; set; }

        /// <summary>true — создаётся новый документ.</summary>
        bool IsNew { get; set; }
    }
}
