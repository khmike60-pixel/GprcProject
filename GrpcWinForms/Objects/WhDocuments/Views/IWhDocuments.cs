using GrpcCommonNet.Library.Common;
using GrpcWinForms.Objects.WhDocuments.Models;
using GrpcWinForms.Objects.WhDocuments.WhDocumentView.Controls;
using SmartLib;
using System.ComponentModel;

namespace GrpcWinForms.Objects.WhDocuments.Views
{
    public interface IWhDocuments
    {
        #region Общие Свойства
        bool DialogMode { get; }

        /// <summary>Строки списка (документ и вычисляемые колонки).</summary>
        BindingList<WhDocumentRow> Documents { get; set; }

        /// <summary>Строки текущего документа (нижняя панель «Товары» — тот же грид, что в форме документа).</summary>
        void ShowLines(IEnumerable<WhDocumentLine> lines);

        /// <summary>Колонка места хранения в нижней панели: место отбора, приёмки или никакой.</summary>
        LinePlaceMode LinePlaces { set; }

        /// <summary>Текущая строка списка; null — нет.</summary>
        WhDocumentRow? CurrentRow { get; }

        /// <summary>
        /// Если текущая строка входит в rows — переводит курсор на ближайшую строку грида не из rows
        /// (следующую, иначе предыдущую). false — такой строки нет.
        /// </summary>
        bool MoveCurrentFrom(ICollection<WhDocumentRow> rows);

        /// <summary>Новая строка списка — перед текущей; становится текущей.</summary>
        void InsertBeforeCurrent(WhDocumentRow row);
        #endregion

        #region Фильтры

        /// <summary>Ветка типов, для которой открыт список (из меню). Задаёт набор типов для «Новый».</summary>
        DocumentType Type { get; set; }

        /// <summary>Период по дате документа.</summary>
        PeriodBox Period { get; }

        /// <summary>Тип в фильтре «Тип док.» (может быть уже ветки списка); null — ветка списка.</summary>
        DocumentType? FilterType { get; }

        /// <summary>Отправитель; 0 — без отбора.</summary>
        int FilterContragentFromId { get; }

        /// <summary>Получатель; 0 — без отбора.</summary>
        int FilterContragentToId { get; }

        /// <summary>«Со склада» (с вложенными местами); 0 — без отбора.</summary>
        int FilterLocationFromId { get; }

        /// <summary>«На склад» (с вложенными местами); 0 — без отбора.</summary>
        int FilterLocationToId { get; }

        /// <summary>Вхождение в номер.</summary>
        string FilterNumber { get; }

        #endregion

        #region Права

        /// <summary>«Новый»: есть право на редактирование хотя бы одного вида документов списка.</summary>
        bool CreateEnabled { set; }

        /// <summary>«Удалить»: то же; права на каждый документ проверяются при удалении.</summary>
        bool DeleteEnabled { set; }

        #endregion

        #region Методы

        /// <summary>Документ в текущей строке списка (null — строки нет).</summary>
        WhDocument? CurrentDocument { get; }

        /// <summary>Документы помеченных строк.</summary>
        IList<WhDocument> MarkedDocuments { get; }

        /// <summary>Снять пометки строк.</summary>
        void ClearMarks();

        /// <summary>Выбор типа нового документа, когда подходит несколько типов.</summary>
        void ChooseDocumentType(IList<DocumentType> types, Action<DocumentType> chosen);

        /// <summary>
        /// Открывает форму документа по его типу (DocumentType.Form) немодально.
        /// Уже открытый документ (тот же Id) не открывается второй раз, а активируется.
        /// Сохраняет документ сама форма; об изменении сообщает WhDocumentEventService.
        /// </summary>
        void OpenDocument(WhDocument document, bool isNew);

        /// <summary>
        /// Форма статусов документа (модально). true — статусы записаны
        /// (список переизобразит документ по событию WhDocumentEventService).
        /// </summary>
        bool EditStatuses(WhDocument document);

        /// <summary>Вызывает действие в потоке формы (событие может прийти из другого потока).</summary>
        void RunOnUiThread(Action action);

        void ShowMessage(string text, string caption = "");

        /// <summary>Видимость колонок «Приход» и «Расход» (в расходных документах «Приход» скрыт, в приходных — «Расход»).</summary>
        void SetDirectionColumns(bool showIncome, bool showOutcome);

        bool Confirm(string text, string caption = "");

        #endregion

        #region События

        event EventHandler? CreateRequested;
        event EventHandler? EditRequested;
        event EventHandler? DeleteRequested;
        event EventHandler? RefreshRequested;

        /// <summary>«Статусы» для документа текущей строки.</summary>
        event EventHandler? StatusesRequested;

        /// <summary>Текущая строка списка сменилась (или список перезагружен).</summary>
        event EventHandler? CurrentDocumentChanged;

        #endregion
    }
}
