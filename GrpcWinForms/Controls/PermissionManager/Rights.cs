using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.Permission;
using GrpcWinForms.GrpcUtils;

namespace GrpcWinForms.Controls.PermissionManager
{
    /// <summary>
    /// Права текущего пользователя. Читаются с сервера каждый раз (при открытии формы и после изменения
    /// документа), ничего не хранится: изменённые права действуют без перезапуска программы.
    /// Право только запрещает: остальную доступность кнопок решает форма.
    /// Объект, не описанный в правах, не ограничен.
    /// </summary>
    public static class Rights
    {
        public const int View = 10;
        public const int Edit = 30;

        /// <summary>Объект прав типа документа.</summary>
        public static string CodeOf(string? documentTypeCode) => "Doc." + documentTypeCode;

        /// <summary>Права на объекты по кодам — наибольшие по всем субъектам пользователя (списки, меню).</summary>
        public static async Task<IReadOnlyDictionary<string, int>> GetAsync(IEnumerable<string> codes) =>
            (await ReadAsync(codes)).ToDictionary(r => r.Code, r => r.Value);

        /// <summary>Уровень права на один объект.</summary>
        public static async Task<int> GetAsync(string code) => (await GetRightAsync(code)).Value;

        /// <summary>
        /// Для Load формы: можно ли в ней править. Права читаются под курсором ожидания; не прочитались —
        /// сообщение, и править нельзя.
        /// </summary>
        public static async Task<bool> CanEditAsync(System.Windows.Forms.Form form, string code) =>
            (await ReadForFormAsync(form, code)).CanEdit;

        /// <summary>То же вместе с «Проверяет» и «Утверждает». Не прочитались — сообщение и ничего нельзя.</summary>
        public static async Task<ObjectRight> ReadForFormAsync(System.Windows.Forms.Form form, string code)
        {
            string error;
            try
            {
                using (GrpcWinForms.Models.Utils.Busy(form)) return await GetRightAsync(code);
            }
            catch (Exception ex)
            {
                error = ex.Message;
            }
            if (!form.IsDisposed)
                System.Windows.Forms.MessageBox.Show(form, error, form.Text,
                    System.Windows.Forms.MessageBoxButtons.OK, System.Windows.Forms.MessageBoxIcon.Error);
            return ObjectRight.None;
        }

        /// <summary>Право на один объект вместе с «Проверяет» и «Утверждает».</summary>
        public static async Task<ObjectRight> GetRightAsync(string code)
        {
            UserRight? right = (await ReadAsync(new[] { code })).FirstOrDefault();
            return right == null ? ObjectRight.None : new ObjectRight(right.Value, right.CanCheck, right.CanApprove);
        }

        private static async Task<List<UserRight>> ReadAsync(IEnumerable<string> codes)
        {
            var request = new UserRightsRequest();
            request.Codes.AddRange(codes.Distinct());
            if (request.Codes.Count == 0) return new List<UserRight>();

            UserRightsResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Permission.GetUserRightsAsync(request).ResponseAsync);
            Check(response.Result);
            return response.Rights.ToList();
        }

        /// <summary>
        /// Права на складской документ по его складам и организациям. В форме и в строке ордера —
        /// права на тип ордера. typeCode — права на документ другого типа с теми же складом и организацией.
        /// </summary>
        public static async Task<DocumentRights> OfDocumentAsync(WhDocument document, string? typeCode = null)
        {
            var request = new DocumentRightsRequest
            {
                TypeCode = typeCode ?? (document.View ?? document.Type)?.Code ?? string.Empty,
                LocationFromId = Id(document.LocationFrom?.Id),
                LocationToId = Id(document.LocationTo?.Id),
                ContragentFromId = Id(document.ContragentFrom?.Id),
                ContragentToId = Id(document.ContragentTo?.Id)
            };
            DocumentRightsResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Permission.GetDocumentRightsAsync(request).ResponseAsync);
            Check(response.Result);
            return new DocumentRights(response.Value, response.Actions.ToDictionary(a => a.Code, a => a.Value > 0));
        }

        /// <summary>
        /// Права на документ типа typeCode без учёта склада и организации: наибольшие по всем субъектам.
        /// Для контрактов. Тип без своего объекта прав берёт права ближайшего родителя.
        /// </summary>
        public static Task<DocumentRights> OfTypeAsync(string typeCode) => OfDocumentAsync(new WhDocument(), typeCode);

        /// <summary>
        /// Склады, на которых у пользователя есть право value (View, Edit) на объект code: «WhStock», CodeOf(тип документа).
        /// </summary>
        public static async Task<HashSet<int>> WarehousesAsync(string code, int value)
        {
            var request = new AllowedWarehousesRequest { Code = code, Value = value };
            AllowedWarehousesResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Permission.ListAllowedWarehousesAsync(request).ResponseAsync);
            Check(response.Result);
            return response.Ids.ToHashSet();
        }

        private static int Id(int? id) => id is > 0 ? id.Value : 0;

        private static void Check(Result result)
        {
            if (result.Status != Status.Ok)
                throw new InvalidOperationException("Не удалось прочитать права: " + result.Message);
        }
    }

    /// <summary>
    /// Право пользователя на объект. Кнопки «Проверить» и «Утвердить» доступны по CanCheck и CanApprove,
    /// независимо от права на редактирование.
    /// </summary>
    public sealed record ObjectRight(int Value, bool CanCheck, bool CanApprove)
    {
        public static readonly ObjectRight None = new(0, false, false);

        public bool CanView => Value >= Rights.View;
        public bool CanEdit => Value >= Rights.Edit;
    }

    /// <summary>Права пользователя на документ: раздел и действия (статусы, откат).</summary>
    public sealed class DocumentRights
    {
        public const string Revert = "REVERT";

        /// <summary>Прав нет (или они ещё не прочитаны).</summary>
        public static readonly DocumentRights None = new(0, new Dictionary<string, bool>());

        private readonly int value;
        private readonly IReadOnlyDictionary<string, bool> actions;

        public DocumentRights(int value, IReadOnlyDictionary<string, bool> actions)
        {
            this.value = value;
            this.actions = actions;
        }

        public bool CanView => value >= Rights.View;

        /// <summary>Создание, правка и удаление документа.</summary>
        public bool CanEdit => value >= Rights.Edit;

        /// <summary>
        /// Действие: категория нового статуса (DRAFT … CANCELLED) или Revert.
        /// Действие не описано в объектах прав — нужно право на редактирование.
        /// </summary>
        public bool Can(string? action) =>
            CanView && (actions.TryGetValue(action ?? string.Empty, out bool allowed) ? allowed : CanEdit);
    }
}
