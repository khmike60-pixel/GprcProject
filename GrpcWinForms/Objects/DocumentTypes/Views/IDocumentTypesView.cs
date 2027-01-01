using GrpcCommonNet.Library.Common;
using GrpcWinForms.Objects.DocumentTypes.Models;

namespace GrpcWinForms.Objects.DocumentTypes.Views
{
    public interface IDocumentTypesView : IDocumentTypeDialogs
    {
        /// <summary>Код типа, ветку которого показывать. Пустой — весь справочник.</summary>
        string HeadCode { get; }

        /// <summary>Форма открыта для выбора типа (двойной клик выбирает и закрывает форму).</summary>
        bool DialogMode { get; }

        /// <summary>Выбранный тип в режиме выбора.</summary>
        DocumentType? SelectedItem { get; set; }

        /// <summary>Тип в текущей строке грида (null — строки нет).</summary>
        TreeDocumentType? CurrentItem { get; }

        /// <summary>Типы, строки которых отмечены в гриде.</summary>
        IList<TreeDocumentType> CheckedItems { get; }

        void ShowLoading(bool loading);

        /// <summary>Перестраивает дерево полностью.</summary>
        void ShowTree(IList<TreeDocumentType> items);

        /// <summary>Добавляет узел первым потомком текущего. false — текущего узла нет.</summary>
        bool InsertChildOfCurrent(TreeDocumentType item);

        /// <summary>Заменяет данные текущего узла.</summary>
        void ReplaceCurrent(TreeDocumentType item);

        /// <summary>Заменяет данные узлов (по Id); текущая строка и отметки не меняются.</summary>
        void ReplaceItems(IEnumerable<TreeDocumentType> items);

        /// <summary>
        /// Обновляет перенесённый узел по данным сервера, а у подчинённых ему — путь и вид документа.
        /// </summary>
        void UpdateMoved(TreeDocumentType item);

        /// <summary>Убирает узлы из дерева без перезагрузки.</summary>
        void RemoveItems(IEnumerable<int> ids);

        void ShowStatuses(TreeDocumentType documentType);

        /// <summary>
        /// Выбор типов, в которые переносятся статусы типа source. types — типы того же вида.
        /// null — пользователь отказался.
        /// </summary>
        StatusTransferChoice? ChooseTransferTargets(TreeDocumentType source, IReadOnlyList<TreeDocumentType> types);

        void CloseWithResult(System.Windows.Forms.DialogResult result);

        event EventHandler? ViewLoaded;
        event EventHandler? RefreshRequested;
        event EventHandler? ItemDoubleClicked;

        event EventHandler? CreateRequested;
        event EventHandler? EditRequested;
        event EventHandler? DeleteRequested;
        event EventHandler? StatusesRequested;
        event EventHandler? TransferRequested;

        /// <summary>«Утвердить» или «Проверить»; с Ctrl — снять отметку.</summary>
        event EventHandler<DocumentTypeStateEventArgs>? StateRequested;

        /// <summary>Пользователь перенёс узел в гриде.</summary>
        event EventHandler<DocumentTypeMovedEventArgs>? NodeMoved;
    }
}
