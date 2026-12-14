using GrpcCommonNet.Library.Common;
using GrpcWinForms.Controls.TreeBox;
using SmartLib;
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace GrpcWinForms.Objects.WhDocuments.Views
{
    public interface IWhDocuments
    {
        #region Общие Свойства
        bool DialogMode { get; }
        BindingList<WhDocument> Documents { get; set; }
        int Row { get; set; }                   // Строка позиционирования в гриде
        IList<int> SelectedRows { get; set; }   // Список выделенных строк в гриде (номера строк)
        #endregion

        #region Свойства формы зоны фильтрации
        PeriodBox Period { get; set; }
        Contragent ContragentTo {  get; set; }
        Contragent ContragentFrom { get; set; }
        Stock StockTo { get; set; }
        Stock StockFrom { get; set; }
        DocumentType Type { get; set; }
        string Number { get; set; }
        Location PlaceTo { get; set; }
        Location PlaceFrom { get; set; }

        #endregion

        #region Методы

        /// <summary>Документ в текущей строке списка (null — строки нет).</summary>
        WhDocument? CurrentDocument { get; }

        /// <summary>Выбор типа нового документа, когда подходит несколько типов.</summary>
        void ChooseDocumentType(IList<DocumentType> types, Action<DocumentType> chosen);

        /// <summary>
        /// Открывает форму документа по его типу (DocumentType.Form).
        /// Возвращает изменённую копию или null, если пользователь отказался или форма не открылась.
        /// </summary>
        WhDocument? EditDocument(WhDocument document, bool isNew);

        void ShowMessage(string text, string caption = "");

        #endregion

        #region События

        event EventHandler? CreateRequested;
        event EventHandler? EditRequested;

        #endregion


    }
}
