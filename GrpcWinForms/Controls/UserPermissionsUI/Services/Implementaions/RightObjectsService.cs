using C1.Win.FlexGrid;
using GrpcWinForms.Controls.UserPermissionsUI.Models;
using GrpcWinForms.Controls.UserPermissionsUI.Services.Interfaces;
using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.Permission;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using System.Windows.Forms;
using GrpcWinForms.GrpcUtils;

namespace GrpcWinForms.Controls.UserPermissionsUI.Services.Implementaions
{
    public class RightObjectsService : IRightObjectsService
    {
        private readonly PermissionDbSources _dbSources = new()
        {
            LocalDbName = "hubtrade",
            GlobalDbName = "global_db"
        };
        private readonly DbType _typeSource;

        public RightObjectsService(RightsScope scope)
        {
            _typeSource = scope.IsGlobal ? DbType.DbGlobal : DbType.DbLocal;
        }

        public async Task<List<RightObjectTreeModel>> GetAsync()
        {
            GetRightObjectsRequest request = new() { DbSources = _dbSources, DbType = _typeSource };
            GetRightObjectsResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Permission.GetRightObjectsAsync(request));
            Check(response.Result);
            return response.RightObjects.Select(ToRightObjectTreeModel).ToList();
        }

        public async Task<RightObjectTreeModel> AddAsync(int parentId)
        {
            RightObjectRequest request = new()
            {
                DbSources = _dbSources,
                DbType = _typeSource,
                RightObject = new RightObject()
                {
                    Parent = new() { Id = parentId },
                    Name = await GenerateUniqueAsync("Новое имя", IsNameExistsAsync),
                    Code = await GenerateUniqueAsync("New code", IsCodeExistsAsync)
                }
            };
            RightObjectResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Permission.AddRightObjectAsync(request));
            Check(response.Result);
            return ToRightObjectTreeModel(response.RightObject);
        }

        public async Task EditAsync(RightObjectTreeModel model)
        {
            RightObjectRequest request = new()
            {
                DbSources = _dbSources,
                DbType = _typeSource,
                RightObject = new RightObject()
                {
                    Id = model.Id,
                    Parent = new() { Id = model.ParentId },
                    Name = model.Name,
                    Code = model.Code,
                    CheckAndApproveEnable = model.CheckAndApproveEnable
                }
            };
            RightObjectResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Permission.EditRightObjectAsync(request));
            Check(response.Result);
        }

        public async Task DeleteAsync(int id)
        {
            DeleteRightObjectRequest request = new() { DbSources = _dbSources, DbType = _typeSource, Id = id };
            DeleteRightObjectResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Permission.DeleteRightObjectAsync(request));
            Check(response.Result);
        }

        public async Task MoveAsync(int id, int parentId)
        {
            MoveRightObjectRequest request = new()
            {
                DbSources = _dbSources,
                DbType = _typeSource,
                Id = id,
                ParentId = parentId
            };
            BoolResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Permission.MoveRightObjectAsync(request));
            Check(response.Result);
        }

        private async Task<bool> IsNameExistsAsync(string name)
        {
            IsRightObjectNameExistsRequest request = new()
            {
                DbSources = _dbSources,
                DbType = _typeSource,
                Name = name,
                ExcludeId = -1
            };
            BoolResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Permission.IsRightObjectNameExistsAsync(request));
            Check(response.Result);
            return response.Response;
        }

        private async Task<bool> IsCodeExistsAsync(string code)
        {
            IsRightObjectCodeExistsRequest request = new()
            {
                DbSources = _dbSources,
                DbType = _typeSource,
                Code = code,
                ExcludeId = -1
            };
            BoolResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Permission.IsRightObjectCodeExistsAsync(request));
            Check(response.Result);
            return response.Response;
        }

        /// <summary>Первое свободное «префикс N».</summary>
        private static async Task<string> GenerateUniqueAsync(string prefix, Func<string, Task<bool>> exists)
        {
            for (int number = 1; number < 2048; number++)
            {
                string value = $"{prefix} {number}";
                if (!await exists(value)) return value;
            }
            throw new InvalidOperationException($"Нет свободного значения «{prefix} N»");
        }

        /// <summary>Ошибка сервера — исключение с его текстом. Пустой результат тоже ошибка.</summary>
        private static void Check(Result? result)
        {
            if (result == null) throw new InvalidOperationException("Сервер не вернул результат операции. Обновите сервер.");
            if (result.Status != Status.Ok) throw new InvalidOperationException(result.Message);
        }

        private RightObjectTreeModel ToRightObjectTreeModel(RightObject r)
        {
            return new RightObjectTreeModel()
            {
                Id = r.Id,
                Name = r.Name,
                Code = r.Code,
                ParentId = r.Parent.Id,
                CheckAndApproveEnable = r.CheckAndApproveEnable
            };
        }

    }
}
