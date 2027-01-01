using GrpcCommonNet.Library.Common;
using SmartLib.Base.SmartBox;

namespace GrpcWinForms.Objects.Contragents.Forms
{
    /// <summary>Настройка поля выбора страны: наименование и код.</summary>
    internal static class CountryBox
    {
        public static void Setup(SmartBox box)
        {
            box.ValueMember = nameof(Location.Id);
            box.DisplayMember = nameof(Location.Name);
            box.AddFixedColumn()
               .AddColumn(nameof(Location.Name), "Страна", footer: true)
               .AddColumn(nameof(Location.Code2), "Код", 50);
            box.MinDropDownWidth = 300;
        }
    }
}
