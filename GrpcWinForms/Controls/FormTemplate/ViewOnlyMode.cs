using System.ComponentModel;

namespace GrpcWinForms.Controls.FormTemplate
{
    /// <summary>Переводит карточку в просмотр: значения видны, изменить и сохранить их нельзя.</summary>
    internal static class ViewOnlyMode
    {
        public static void Apply(Form form)
        {
            form.Text += " — просмотр";
            Close(form.Controls);
        }

        private static void Close(Control.ControlCollection controls)
        {
            foreach (Control control in controls)
            {
                if (control is IButtonControl or C1.Win.Input.Base.C1ButtonBase)
                {
                    // «ОК» именно скрывается: формы сами включают его после загрузки и сохранения
                    if (control.Name.Contains("Cancel", StringComparison.OrdinalIgnoreCase)) control.Text = "Закрыть";
                    else if (control.Name.EndsWith("Ok", StringComparison.OrdinalIgnoreCase)) control.Visible = false;
                    else control.Enabled = false;
                }
                else if (TypeDescriptor.GetProperties(control)["ReadOnly"] is { IsReadOnly: false } readOnly
                    && readOnly.PropertyType == typeof(bool))
                    readOnly.SetValue(control, true);       // поля, списки и составные элементы
                else if (control is ButtonBase or ListControl or DateTimePicker)
                    control.Enabled = false;                // флажки и прочее без ReadOnly
                else
                    Close(control.Controls);
            }
        }
    }
}
