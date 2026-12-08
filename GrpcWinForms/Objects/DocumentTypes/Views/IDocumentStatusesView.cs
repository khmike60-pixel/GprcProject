using GrpcCommonNet.Library.Common;
using System.ComponentModel;

namespace GrpcWinForms.Objects.DocumentTypes.Views
{
    public interface IDocumentStatusesView : IDocumentStatusDialogs
    {
        /// <summary>Тип документа, статусы которого показываются.</summary>
        int DocumentTypeId { get; }

        /// <summary>Заменяет данные грида полностью (только по загрузке/обновлению).</summary>
        BindingList<DocumentStatus> Statuses { set; }

        /// <summary>Статус в текущей строке грида (null — строки нет).</summary>
        DocumentStatus? CurrentStatus { get; }

        /// <summary>Статусы, строки которых отмечены в первой колонке грида.</summary>
        IList<DocumentStatus> CheckedStatuses { get; }

        /// <summary>Порядок для нового статуса: следующий после максимального в гриде.</summary>
        int NextOrder { get; }

        /// <summary>Добавляет статус в грид новой строкой перед текущей (без полной перезагрузки списка).</summary>
        void InsertStatusBeforeCurrent(DocumentStatus status);

        /// <summary>Заменяет данные статуса в гриде, обновляя только его строку.</summary>
        void ReplaceStatus(DocumentStatus oldStatus, DocumentStatus newStatus);

        /// <summary>Убирает удалённые статусы из грида (без полной перезагрузки); отметки оставшихся сохраняются.</summary>
        void RemoveStatuses(IEnumerable<DocumentStatus> statuses);

        event EventHandler? ViewLoaded;
        event EventHandler? RefreshRequested;
        event EventHandler? CreateRequested;
        event EventHandler? EditRequested;
        event EventHandler? DeleteRequested;
    }
}
