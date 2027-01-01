using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.Permission;
using GrpcWinForms.Controls.UserPermissionsUI.Models;
using GrpcWinForms.Controls.UserPermissionsUI.Services.Interfaces;
using GrpcWinForms.GrpcUtils;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;

namespace GrpcWinForms.Controls.UserPermissionsUI.Services.Implementaions
{
    public class RolesService : IRolesService
    {
        private readonly string _dbName;

        public RolesService(string sourceDbName)
        {
            _dbName = sourceDbName;
        }

        public async Task<List<RoleModel>> GetAsync()
        {
            GetRolesResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Permission.GetRolesAsync(new GetRolesRequest { DbName = _dbName }));
            if (response.Result?.Status == Status.NotFound) return new List<RoleModel>();       // ролей нет
            Check(response.Result);
            return response.Roles.Select(ToModel).ToList();
        }

        public async Task<RoleModel> AddAsync()
        {
            var request = new RoleRequest { DbName = _dbName, Role = new Role() };
            RoleResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Permission.AddRoleAsync(request));
            Check(response.Result);
            return ToModel(response.Role);
        }

        public async Task<RoleModel> EditAsync(RoleModel role)
        {
            var request = new RoleRequest
            {
                DbName = _dbName,
                Role = new Role
                {
                    Id = role.Id,
                    Name = role.Name,
                    Default = role.IsDefault,
                    Checked = role.IsChecked,
                    Approved = role.IsApproved
                }
            };
            RoleResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Permission.EditRoleAsync(request));
            Check(response.Result);
            return ToModel(response.Role);
        }

        public async Task DeleteAsync(int roleId)
        {
            var request = new DeleteRoleRequest { DbName = _dbName };
            request.Ids.Add(roleId);
            UndeleteRoleResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Permission.DeleteRoleAsync(request));
            Check(response.Result);
        }

        public async Task<RoleModel> DuplicateAsync(int roleId)
        {
            var request = new DuplicateRoleRequest { DbName = _dbName, SourceRole = new Role { Id = roleId } };
            RoleResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Permission.DuplicateRoleAsync(request));
            Check(response.Result);
            return ToModel(response.Role);
        }

        public async Task<List<RightValueValue>> GetLevelsAsync()
        {
            GetRightValuesResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Permission.GetRightValuesAsync(new GetRightValuesRequest { DbName = _dbName }));
            Check(response.Result);
            return response.RightValueValues.OrderBy(v => v.Value).ToList();
        }

        public async Task<List<RoleRightTreeModel>> GetRightsAsync(int roleId)
        {
            var request = new GetRoleRightsRequest { DbName = _dbName, RoleId = roleId };
            RoleRightsResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Permission.GetRoleRightsAsync(request));
            Check(response.Result);
            return response.Rights.Rights.Select(ToModel).ToList();
        }

        public async Task<(RoleModel Role, List<RoleRightTreeModel> Rights)> SetRightAsync(
            int roleId, RoleRightTreeModel right, bool withNested)
        {
            var request = new SetRoleRightRequest
            {
                DbName = _dbName,
                RoleId = roleId,
                WithNested = withNested,
                Right = new RightValue
                {
                    Right = new RightObject { Id = right.Id },
                    Value = new Permission
                    {
                        Value = (PermissionValue)right.Value,
                        CanCheck = right.CheckValue,
                        CanApprove = right.ApproveValue
                    }
                }
            };
            RoleRightsResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Permission.SetRoleRightAsync(request));
            Check(response.Result);
            return (ToModel(response.Rights.Role), response.Rights.Rights.Select(ToModel).ToList());
        }

        private static RoleModel ToModel(Role role) => new()
        {
            Id = role.Id,
            Name = role.Name,
            IsDefault = role.Default,
            IsChecked = role.Checked,
            CheckedBy = role.CheckBy,
            IsApproved = role.Approved,
            ApprovedBy = role.ApproveBy
        };

        internal static RoleRightTreeModel ToModel(RightValue right) => new()
        {
            Id = right.Right.Id,
            ParentId = right.Right.Parent?.Id ?? 0,
            Name = right.Right.Name,
            Value = (int)right.Value.Value,
            CheckValue = right.Value.CanCheck,
            ApproveValue = right.Value.CanApprove,
            CheckAndApproveEnable = right.Right.CheckAndApproveEnable,
            IsAction = right.Right.IsAction
        };

        /// <summary>Ошибка сервера — исключение с его текстом. Пустой результат тоже ошибка.</summary>
        private static void Check(Result? result)
        {
            if (result == null) throw new InvalidOperationException("Сервер не вернул результат операции. Обновите сервер.");
            if (result.Status != Status.Ok) throw new InvalidOperationException(result.Message);
        }
    }
}
