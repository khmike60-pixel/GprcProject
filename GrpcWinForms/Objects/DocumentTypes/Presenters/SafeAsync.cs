using GrpcWinForms.Objects.DocumentTypes.Views;

namespace GrpcWinForms.Objects.DocumentTypes.Presenters
{
    /// <summary>
    /// Запуск асинхронных обработчиков событий view. Необработанное исключение в async void
    /// завершило бы приложение, поэтому оно перехватывается и показывается пользователю.
    /// </summary>
    internal static class SafeAsync
    {
        public static async void Run(IDocumentTypeDialogs dialogs, Func<Task> action)
        {
            try
            {
                await action();
            }
            catch (Exception ex)
            {
                dialogs.ShowMessage("Непредвиденная ошибка: " + ex.Message, "Ошибка");
            }
        }

        public static async void Run(IDocumentStatusTransitionsView view, Func<Task> action)
        {
            try
            {
                await action();
            }
            catch (Exception ex)
            {
                view.ShowMessage("Непредвиденная ошибка: " + ex.Message, "Ошибка");
            }
        }

        public static async void Run(IDocumentStatusDialogs dialogs, Func<Task> action)
        {
            try
            {
                await action();
            }
            catch (Exception ex)
            {
                dialogs.ShowMessage("Непредвиденная ошибка: " + ex.Message, "Ошибка");
            }
        }
    }
}
