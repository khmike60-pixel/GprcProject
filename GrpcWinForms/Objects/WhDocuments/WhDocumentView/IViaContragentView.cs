using GrpcCommonNet.Library.Common;

namespace GrpcWinForms.Objects.WhDocuments.WhDocumentView
{
    /// <summary>Форма с полем «Через кого» (физлицо).</summary>
    public interface IViaContragentView
    {
        /// <summary>Физлицо; null — не указано.</summary>
        Contragent? ViaContragent { get; set; }

        /// <summary>Меняется в черновике и у подтверждённого документа, до исполнения.</summary>
        bool ViaContragentReadOnly { set; }
    }
}
