using GrpcCommonNet.Library.Common;
using System.ComponentModel;

namespace GrpcWinForms.Objects.SalePurchaseTypes.Views
{
    public interface ISalePurchaseTypesView
    {
        /// <summary>Список типов; присваивание привязывает его к гриду.</summary>
        BindingList<SalePurchaseType> SalePurchaseTypes { get; set; }

        /// <summary>Используемые валюты текущего типа.</summary>
        BindingList<CurrencyUsing> Currencies { get; set; }

        SalePurchaseType? CurrentType { get; }

        /// <summary>Отмеченные типы, а если отметок нет — текущий.</summary>
        IReadOnlyList<SalePurchaseType> SelectedTypes { get; }

        void InsertType(SalePurchaseType type);
        void ReplaceType(SalePurchaseType oldType, SalePurchaseType newType);
        void ReplaceTypes(IReadOnlyList<(SalePurchaseType Old, SalePurchaseType New)> types);

        /// <summary>Карточка типа (null — новый). Возвращает сохранённую запись или null.</summary>
        SalePurchaseType? EditType(SalePurchaseType? type);

        /// <summary>Отмеченные валюты справа, а если отметок нет — текущая.</summary>
        IReadOnlyList<CurrencyUsing> SelectedCurrencies { get; }

        /// <summary>Выбор валюты в справочнике; null — отказ.</summary>
        Currency? ChooseCurrency();

        /// <summary>Добавляет валюту последней строкой и делает её текущей.</summary>
        void AppendCurrency(CurrencyUsing currency);
        void RemoveCurrencies(IReadOnlyList<CurrencyUsing> currencies);

        bool Confirm(string question);
        void ShowMessage(string message);
        void ShowError(string message);
    }
}
