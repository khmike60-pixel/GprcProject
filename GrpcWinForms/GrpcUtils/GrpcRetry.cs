using Grpc.Core;
using GrpcWinForms.Forms;
using GrpcWinForms.Models;
using System;
using System.Diagnostics;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace GrpcWinForms.GrpcUtils
{
    public static class GrpcRetry
    {
        /// <summary>
        /// Для фабрики, возвращающей AsyncUnaryCall<T> (стандартный gRPC async метод).
        /// </summary>
        public static async Task<T> CallAsync<T>(Func<AsyncUnaryCall<T>> grpcCallFactory, int maxRetries = 1)
        {
            RememberUiContext();
            int attempts = 0;
            while (true)
            {
                string token = MainClass.Token;
                try
                {
                    var call = grpcCallFactory();
                    return await call.ResponseAsync.ConfigureAwait(false);
                }
                catch (RpcException ex) when (ex.StatusCode == StatusCode.Unauthenticated)
                {
                    if (attempts >= maxRetries) throw;
                    attempts++;
                    if (!await AuthorizeOnUiAsync(token).ConfigureAwait(false)) throw;
                }
            }
        }

        /// <summary>
        /// Для фабрики, возвращающей Task<T>
        /// </summary>
        public static async Task<T> CallAsync<T>(Func<Task<T>> func, int maxRetries = 1)
        {
            RememberUiContext();
            int attempts = 0;
            while (true)
            {
                string token = MainClass.Token;
                try
                {
                    return await func().ConfigureAwait(false);
                }
                catch (RpcException ex) when (ex.StatusCode == StatusCode.Unauthenticated)
                {
                    if (attempts >= maxRetries) throw;
                    attempts++;
                    if (!await AuthorizeOnUiAsync(token).ConfigureAwait(false)) throw;
                }
            }
        }

        public static async Task CallAsync(Func<Task> func, int maxRetries = 1)
        {
            RememberUiContext();
            int attempts = 0;
            while (true)
            {
                string token = MainClass.Token;
                try
                {
                    await func().ConfigureAwait(false);
                    return;
                }
                catch (RpcException ex) when (ex.StatusCode == StatusCode.Unauthenticated)
                {
                    if (attempts >= maxRetries) throw;
                    attempts++;
                    if (!await AuthorizeOnUiAsync(token).ConfigureAwait(false)) throw;
                }
            }
        }

        public static T Call<T>(Func<T> func, int maxRetries = 1)
        {
            int attempts = 0;
            while (true)
            {
                try
                {
                    return func();
                }
                catch (RpcException ex) when (ex.StatusCode == StatusCode.Unauthenticated)
                {
                    if (attempts >= maxRetries) throw;
                    attempts++;
                    if (!Authorization()) throw;
                }
            }
        }

        public static void Call(Action action, int maxRetries = 1)
        {
            int attempts = 0;
            while (true)
            {
                try
                {
                    action();
                    return;
                }
                catch (RpcException ex) when (ex.StatusCode == StatusCode.Unauthenticated)
                {
                    if (attempts >= maxRetries) throw;
                    attempts++;
                    if (!Authorization()) throw;
                }
            }
        }

        // Контекст UI-потока: запоминается при первом вызове из формы
        private static SynchronizationContext? uiContext;
        private static readonly object authLock = new object();
        private static Task<bool>? pendingAuth;

        private static void RememberUiContext()
        {
            if (uiContext == null && SynchronizationContext.Current is WindowsFormsSynchronizationContext current)
                uiContext = current;
        }

        /// <summary>
        /// Повторный вход в UI-потоке: после ConfigureAwait(false) код выполняется в потоке пула,
        /// а окна WinForms можно открывать только в UI-потоке.
        /// Если одновременно отказали несколько запросов, окно входа открывается одно на всех.
        /// usedToken — токен, с которым запрос получил отказ: если он уже заменён, вход не нужен.
        /// </summary>
        private static Task<bool> AuthorizeOnUiAsync(string usedToken)
        {
            TaskCompletionSource<bool> result;
            lock (authLock)
            {
                if (pendingAuth != null && !pendingAuth.IsCompleted) return pendingAuth;
                if (MainClass.Token != usedToken) return Task.FromResult(true);

                result = new TaskCompletionSource<bool>(TaskCreationOptions.RunContinuationsAsynchronously);
                pendingAuth = result.Task;
            }

            void Run()
            {
                try { result.SetResult(Authorization()); }
                catch (Exception ex) { result.SetException(ex); }
            }

            if (uiContext != null) uiContext.Post(_ => Run(), null);
            else Run();
            return result.Task;
        }

        /// <summary>
        /// Повторный вход. Вызывать только в UI-потоке.
        /// false — пользователь отказался, приложение закрывается.
        /// </summary>
        public static bool Authorization()
        {
            using LoginForm loginForm = new LoginForm();
            while (true)
            {
                if (MessageBox.Show("Вы долго не работали в приложении и Вам необходимо авторизоваться! Готовы?\n" +
                    "Если Вы ответите Отмена, то приложение будет закрыто", "Ошибка авторизации", MessageBoxButtons.OKCancel, MessageBoxIcon.Warning) == DialogResult.Cancel)
                {
                    Application.Exit();
                    return false;
                }
                if (loginForm.ShowDialog() == DialogResult.OK) return true;
            }
        }

        // Вызывается из формы или временной кнопки
        public static async Task<int> SimulateUnauthThenSuccessAsync()
        {
            int counter = 0;
            int result = await GrpcRetry.CallAsync<int>(async () =>
            {
                await Task.Delay(10); // имитация работы
                if (counter++ == 0)
                {
                    Debug.WriteLine("Simulate: throwing Unauthenticated");
                    throw new RpcException(new Status(StatusCode.Unauthenticated, "simulated"));
                }
                Debug.WriteLine("Simulate: returning success");
                return 123;
            });
            return result;
        }
    }
}