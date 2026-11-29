using GrpcCommonNet.Library.Common;

namespace GrpcWinForms.GrpcUtils
{
    public static class GrpcResultExtensions
    {
        /// <summary>
        /// Выбрасывает исключение, если сервер вернул статус, отличный от Ok.
        /// </summary>
        /// <param name="result">Результат из ответа сервиса</param>
        /// <param name="failure">Общее описание неудачи (первая строка сообщения)</param>
        /// <param name="details">Заголовок для сообщения сервера (вторая строка)</param>
        public static void EnsureOk(this Result? result, string failure, string details)
        {
            if (result == null || result.Status == Status.Ok) return;

            throw new Exception(string.Join(Environment.NewLine,
                failure,
                $"{details}: {result.Message}"));
        }
    }
}
