using Google.Protobuf.WellKnownTypes;
using GrpcCommonNet.Library.Common;

namespace GrpcWinForms.Objects.DocumentTypes.Models
{
    /// <summary>
    /// Узел дерева типов документов для грида (SmartGrid.BuildTree).
    /// </summary>
    public class TreeDocumentType : SmartLib.ITreeData
    {
        public int Id { get; set; }
        public string Name { get; set; }
        public string Code { get; set; }
        public string Form { get; set; }
        public int ParentId { get; set; }
        public Tree Parent { get; set; }
        public string ParentIds { get; set; }
        public string ParentNames { get; set; }
        public string ViewMaster { get; set; }
        public string ViewDetail { get; set; }
        public Struct Data { get; set; }
        public bool IsDefault { get; set; }
        public bool IsContract { get; set; }
        public int CurrencyType_Id { get; set; }
        public int CountryCurrency_Id { get; set; }
        public int KindId { get; set; }

        /// <summary>Представление (ордер): тип, статусы и документы которого оно показывает; 0 — обычный тип.</summary>
        public int BaseTypeId { get; set; }

        /// <summary>Вид документа (WH, CONTRACT, INVOICE); задаётся у головного типа, потомки наследуют.</summary>
        public string DocKind { get; set; }

        /// <summary>Тип проверен.</summary>
        public bool IsChecked { get; set; }

        /// <summary>Тип утверждён.</summary>
        public bool IsApproved { get; set; }

        /// <summary>Проверен или утверждён: тип, его статусы и переходы закрыты, пока отметка не снята.</summary>
        public bool IsLocked => IsChecked || IsApproved;

        /// <summary>Этап проверки: пусто — не проверен, + — проверен, ■ — утверждён.</summary>
        public string State => IsApproved ? "■" : IsChecked ? "+" : string.Empty;

        /// <summary>Узел дерева из типа документа, как его вернул сервер.</summary>
        public static TreeDocumentType From(DocumentType documentType)
        {
            ArgumentNullException.ThrowIfNull(documentType);

            return new TreeDocumentType
            {
                Id = documentType.Id,
                Name = documentType.Name,
                Code = documentType.Code,
                Form = documentType.Form,
                ParentId = documentType.Parent?.Id ?? 0,
                Parent = documentType.Parent,
                ParentIds = documentType.Ids,
                ParentNames = documentType.Parents,
                ViewMaster = documentType.ViewMaster,
                ViewDetail = documentType.ViewDetail,
                Data = documentType.Data,
                IsDefault = documentType.IsDefault,
                IsContract = documentType.IsContract,
                CurrencyType_Id = documentType.CurrencyType,
                CountryCurrency_Id = documentType.CountryCurrencyId,
                KindId = documentType.KindId,
                BaseTypeId = documentType.BaseTypeId,
                DocKind = documentType.DocKind,
                IsChecked = documentType.Checked != null,
                IsApproved = documentType.Approved != null
            };
        }
    }
}
