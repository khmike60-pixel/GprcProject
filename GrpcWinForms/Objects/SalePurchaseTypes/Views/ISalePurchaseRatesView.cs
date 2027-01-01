using GrpcCommonNet.Library.Common;
using GrpcWinForms.Objects.SalePurchaseTypes.Models;
using System.ComponentModel;

namespace GrpcWinForms.Objects.SalePurchaseTypes.Views
{
    public interface ISalePurchaseRatesView
    {
        DateTime DateStart { get; }
        DateTime DateEnd { get; }

        /// <summary>Выбранный тип продажи/покупки.</summary>
        SalePurchaseType? CurrentType { get; }

        /// <summary>Список типов; выбор сохраняется, при первом показе выбирается тип «по умолчанию».</summary>
        void SetTypes(IReadOnlyList<SalePurchaseType> types);

        /// <summary>Колонки курсов — по валютам типа; страна и валюта типа в заголовке формы.</summary>
        void ShowType(SalePurchaseType? type);

        BindingList<RateRow> Rates { get; set; }
        RateRow? CurrentRate { get; }

        /// <summary>Отмеченные записи, а если отметок нет — текущая.</summary>
        IReadOnlyList<RateRow> SelectedRates { get; }

        void InsertRate(RateRow rate);
        void ReplaceRate(RateRow oldRate, RateRow newRate);
        void ReplaceRates(IReadOnlyList<(RateRow Old, RateRow New)> rates);
        void RemoveRates(IReadOnlyList<RateRow> rates);

        /// <summary>Карточка курсов. isNew — новая запись по образцу rate. Возвращает сохранённую запись или null.</summary>
        SalePurchaseRate? EditRate(SalePurchaseType type, SalePurchaseRate? rate, bool isNew);

        bool Confirm(string question);
        void ShowMessage(string message);
        void ShowError(string message);
    }
}
