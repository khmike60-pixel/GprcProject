using System.Globalization;
using C1.Win.Calendar;

namespace GrpcWinForms.Objects.WhDocuments.WhDocumentView
{
    /// <summary>
    /// Поля шапки складского документа: сообщение об изменении и чтение дат.
    /// Поле даты C1DateEdit при вводе с клавиатуры меняет сначала текст (TextChanged), а значение (Value) —
    /// только при уходе из поля. Поэтому подписка — и на ValueChanged, а пока поле в фокусе, дата берётся из текста:
    /// иначе кнопки сохранения не включались бы.
    /// </summary>
    internal static class HeaderFields
    {
        /// <summary>Вызывает <paramref name="changed"/> при любом изменении полей шапки.</summary>
        public static void Watch(Action changed, params Control[] controls)
        {
            foreach (Control control in controls)
            {
                control.TextChanged += (s, e) => changed();
                if (control is C1DateEdit dateEdit)
                    dateEdit.ValueChanged += (s, e) => changed();
                if (control is SmartLib.Base.SmartBox.SmartBox box)
                    box.SelectedValueChanged += (s, e) => changed();
            }
        }

        /// <summary>Дата в поле, в том числе введённая, но ещё не принятая полем; null — не указана.</summary>
        public static DateTime? DateOf(C1DateEdit edit)
        {
            DateTime? value = edit.Value is DateTime d ? d : null;
            if (!edit.ContainsFocus
                || !DateTime.TryParse(edit.Text, CultureInfo.CurrentCulture, DateTimeStyles.None, out DateTime typed))
                return value;

            // Текст показывает значение без секунд: если ввода не было, возвращается само значение
            bool same = value.HasValue && Math.Abs((value.Value - typed).TotalMinutes) < 1;
            return same ? value : typed;
        }
    }
}
