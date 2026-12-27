using GrpcCommonNet.Library.Common;
using System.ComponentModel;

namespace GrpcWinForms.Objects.DocumentTypes.Views
{
    public interface IDocumentStatusesView : IDocumentStatusDialogs
    {
        /// <summary>Тип документа или представление, статусы которого показываются.</summary>
        int DocumentTypeId { get; }

        /// <summary>
        /// Показывается представление (ордер): статусы основного типа, свои только названия;
        /// статусы не добавляются и не удаляются, переходы — из формы представления.
        /// </summary>
        bool IsView { get; }

        /// <summary>Текущие переходы (для сохранения признака «системный»).</summary>
        IList<DocumentStatusTransition> CurrentTransitions { get; }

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

        /// <summary>Переходы типа (заменяют все); грид показывает их в колонке «Следующие».</summary>
        IList<DocumentStatusTransition> Transitions { set; }

        /// <summary>Заменяет переходы одного статуса, обновляя только его ячейку «Следующие».</summary>
        void ReplaceTransitionsFrom(int fromStatusId, IList<DocumentStatusTransition> transitions);

        /// <summary>Открывает схему переходов типа (матрица «из — в»).</summary>
        void ShowTransitionsMatrix();

        event EventHandler? ViewLoaded;
        event EventHandler? RefreshRequested;
        event EventHandler? CreateRequested;
        event EventHandler? EditRequested;
        event EventHandler? DeleteRequested;

        /// <summary>Пользователь изменил переходы из статуса, в том числе системные (сохраняются сразу).</summary>
        event EventHandler<TransitionsChangedEventArgs>? TransitionsChangeRequested;

        /// <summary>Пользователь открыл схему переходов.</summary>
        event EventHandler? TransitionsMatrixRequested;
    }
}
