using Google.Protobuf.WellKnownTypes;
using Grpc.Core;
using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.Location;
using GrpcCommonNet.Library.Permission;
using GrpcCommonNet.Service.Models;
using GrpcCommonNet.Service.Repository;
using Org.BouncyCastle.Asn1.Ocsp;
using Status = GrpcCommonNet.Library.Common.Status;

namespace GrpcCommonNet.Service.Services
{
    public class PermissionServiceImpl : PermissionServices.PermissionServicesBase
    {
        private readonly PermissionRepository _repo;
        private readonly ILogger<PermissionServiceImpl> _logger;

        public PermissionServiceImpl(PermissionRepository repo, ILogger<PermissionServiceImpl> logger)
        {
            _repo = repo;
            _logger = logger;

        }

        public override async Task<GetPermissionResponse> GetPermission(GetPermissionRequest request, ServerCallContext context)
        {
            UserData userData = new UserData().GetUserData(context);
            _logger.LogDebug($"GetLocation called: {request} UserData : " + "{" + $"User = {userData.User}, Application = {userData.Application}" + "}");

            try
            {
                GetPermissionResponse response = new();

                Permission permission = await _repo.GetPermissionAsync(request, userData);

                if (permission == null) response.Result = new Result { Status = Status.NotFound };
                else
                {
                    response.Permission = permission;
                    response.Result = new Result { Status = Status.Ok };
                }
                return response;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new GetPermissionResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };

            }
        }

        #region Объекты прав
        public override async Task<GetRightObjectsResponse> GetRightObjects(GetRightObjectsRequest request, ServerCallContext context)
        {
            UserData userData = new UserData().GetUserData(context);
            _logger.LogDebug($"GetRightObjects called: {request} UserData : " + "{" + $"User = {userData.User}, Application = {userData.Application}" + "}");

            try
            {
                GetRightObjectsResponse response = new GetRightObjectsResponse();
                List<RightObject> rights = await _repo.GetRightObjectsAsync(request, userData);
                if (rights == null) response.Result = new Result { Status = Status.NotFound };
                else
                {
                    response.RightObjects.AddRange(rights);
                    response.Result = new Result {Status = Status.Ok };
                }
                return response;

            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new GetRightObjectsResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };

            }
        }

        public override async Task<RightObjectResponse> AddRightObject(RightObjectRequest request, ServerCallContext context)
        {
            UserData userData = new UserData().GetUserData(context);
            _logger.LogDebug($"AddRightObject called: {request} UserData : " + "{" + $"User = {userData.User}, Application = {userData.Application}" + "}");

            try
            {
                RightObjectResponse response = new RightObjectResponse();
                RightObject right = await _repo.AddRightObjectAsync(request, userData);
                if (right == null) response.Result = new Result { Status = Status.NotFound };
                else
                {
                    response.RightObject = right;
                    response.Result = new Result { Status = Status.Ok };
                }
                return response;

            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new RightObjectResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };

            }
        }

        public override async Task<RightObjectResponse> EditRightObject(RightObjectRequest request, ServerCallContext context)
        {
            UserData userData = new UserData().GetUserData(context);
            _logger.LogDebug($"EditRightObject called: {request} UserData : " + "{" + $"User = {userData.User}, Application = {userData.Application}" + "}");

            try
            {
                RightObject right = await _repo.EditRightObjectAsync(request, userData);
                return new RightObjectResponse { Result = new Result { Status = Status.Ok }, RightObject = right };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new RightObjectResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        public override async Task<DeleteRightObjectResponse> DeleteRightObject(DeleteRightObjectRequest request, ServerCallContext context)
        {
            UserData userData = new UserData().GetUserData(context);
            _logger.LogDebug($"DeleteRightObject called: {request} UserData : " + "{" + $"User = {userData.User}, Application = {userData.Application}" + "}");

            try
            {
                await _repo.DeleteRightObjectAsync(request, userData);
                return new DeleteRightObjectResponse { Result = new Result { Status = Status.Ok }, Deleted = true };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new DeleteRightObjectResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        public override async Task<BoolResponse> MoveRightObject(MoveRightObjectRequest request, ServerCallContext context)
        {
            UserData userData = new UserData().GetUserData(context);
            _logger.LogDebug($"MoveRightObject called: {request} UserData : " + "{" + $"User = {userData.User}, Application = {userData.Application}" + "}");

            try
            {
                await _repo.MoveRightObjectAsync(request, userData);
                return new BoolResponse { Result = new Result { Status = Status.Ok }, Response = true };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new BoolResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        public override async Task<BoolResponse> IsRightObjectNameExists(IsRightObjectNameExistsRequest request, ServerCallContext context)
        {
            UserData userData = new UserData().GetUserData(context);
            _logger.LogDebug($"IsRightObjectNameExists called: {request} UserData : " + "{" + $"User = {userData.User}, Application = {userData.Application}" + "}");

            try
            {
                bool found = await _repo.IsRightObjectNameExistsAsync(request, userData);
                return new BoolResponse { Result = new Result { Status = Status.Ok }, Response = found };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new BoolResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        public override async Task<BoolResponse> IsRightObjectCodeExists(IsRightObjectCodeExistsRequest request, ServerCallContext context)
        {
            UserData userData = new UserData().GetUserData(context);
            _logger.LogDebug($"IsRightObjectCodeExists called: {request} UserData : " + "{" + $"User = {userData.User}, Application = {userData.Application}" + "}");

            try
            {
                bool found = await _repo.IsRightObjectCodeExistsAsync(request, userData);
                return new BoolResponse { Result = new Result { Status = Status.Ok }, Response = found };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new BoolResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        public override async Task<BoolResponse> IsRightObjectHasForeignKey(IsRightObjectHasForeignKeyRequest request, ServerCallContext context)
        {
            UserData userData = new UserData().GetUserData(context);
            _logger.LogDebug($"IsRightObjectHasForeignKey called: {request} UserData : " + "{" + $"User = {userData.User}, Application = {userData.Application}" + "}");

            try
            {
                bool found = await _repo.IsRightObjectHasForeignKeyAsync(request, userData);
                return new BoolResponse { Result = new Result { Status = Status.Ok }, Response = found };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new BoolResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        public override async Task<BoolResponse> IsRightObjectHasChilds(IsRightObjectHasChildsRequest request, ServerCallContext context)
        {
            UserData userData = new UserData().GetUserData(context);
            _logger.LogDebug($"IsRightObjectHasChilds called: {request} UserData : " + "{" + $"User = {userData.User}, Application = {userData.Application}" + "}");

            try
            {
                bool found = await _repo.IsRightObjectHasChildsAsync(request, userData);
                return new BoolResponse { Result = new Result { Status = Status.Ok }, Response = found };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new BoolResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        public override async Task<GetSubjectsResponse> GetSubjects(GetSubjectsRequest request, ServerCallContext context)
        {
            UserData userData = new UserData().GetUserData(context);
            _logger.LogDebug($"GetSubjects called: {request} UserData : " + "{" + $"User = {userData.User}, Application = {userData.Application}" + "}");

            try
            {
                GetSubjectsResponse response = new();

               int subject_id = await _repo.GetSubjectsAsync(request, userData);

                if (subject_id == 0) response.Result = new Result { Status = Status.NotFound };
                else
                {
                    response.Subject = new Subject() { Id = subject_id };
                    response.Result = new Result { Status = Status.Ok };
                }
                return response;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new GetSubjectsResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };

            }
        }

        public override async Task<GetRightValuesResponse> GetRightValues(GetRightValuesRequest request, ServerCallContext context)
        {
            UserData userData = new UserData().GetUserData(context);
            _logger.LogDebug($"GetRightValues called: {request} UserData : " + "{" + $"User = {userData.User}, Application = {userData.Application}" + "}");

            try
            {
                GetRightValuesResponse response = new();

                List<RightValueValue> rightValues = await _repo.GetRightValuesAsync(request, userData);

                if (rightValues == null || rightValues.Count == 0) response.Result = new Result { Status = Status.NotFound };
                else
                {
                    response.RightValueValues.AddRange(rightValues);
                    response.Result = new Result { Status = Status.Ok };
                }
                return response;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new GetRightValuesResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };

            }
        }

        #endregion

        #region Роли

        public override async Task<GetRolesResponse> GetRoles(GetRolesRequest request, ServerCallContext context)
        {
            UserData userData = new UserData().GetUserData(context);
            _logger.LogDebug($"GetRoles called: {request} UserData : " + "{" + $"User = {userData.User}, Application = {userData.Application}" + "}");

            try
            {
                GetRolesResponse response = new();
                List<Role> roles = await _repo.GetRolesAsync(request, userData);
                if (roles == null || roles.Count == 0) response.Result = new Result { Status = Status.NotFound };
                else
                {
                    if (request.FieldMask == null || request.FieldMask.Paths.Count == 0)
                        response.Roles.AddRange(roles);
                    else
                    {
                        foreach (Role role in roles)
                        {
                            Role new_role = new Role();
                            request.FieldMask.Merge(role, new_role);
                            response.Roles.Add(new_role);
                        }
                    }
                    response.Result = new Result { Status = Status.Ok };
                }
                return response;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new GetRolesResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        public override async Task<RoleResponse> AddRole(RoleRequest request, ServerCallContext context)
        {
            UserData userData = new UserData().GetUserData(context);
            _logger.LogDebug($"AddRole called: {request} UserData : " + "{" + $"User = {userData.User}, Application = {userData.Application}" + "}");

            try
            {
                Role role = await _repo.AddRoleAsync(request, userData);
                return new RoleResponse { Result = new Result { Status = Status.Ok }, Role = role };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new RoleResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        public override async Task<RoleResponse> EditRole(RoleRequest request, ServerCallContext context)
        {
            UserData userData = new UserData().GetUserData(context);
            _logger.LogDebug($"EditRole called: {request} UserData : " + "{" + $"User = {userData.User}, Application = {userData.Application}" + "}");

            try
            {
                Role role = await _repo.EditRoleAsync(request, userData);
                return new RoleResponse { Result = new Result { Status = Status.Ok }, Role = role };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new RoleResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        public override async Task<UndeleteRoleResponse> DeleteRole(DeleteRoleRequest request, ServerCallContext context)
        {
            UserData userData = new UserData().GetUserData(context);
            _logger.LogDebug($"DeleteRole called: {request} UserData : " + "{" + $"User = {userData.User}, Application = {userData.Application}" + "}");

            try
            {
                await _repo.DeleteRoleAsync(request, userData);
                return new UndeleteRoleResponse { Result = new Result { Status = Status.Ok } };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new UndeleteRoleResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        public override async Task<RoleResponse> DuplicateRole(DuplicateRoleRequest request, ServerCallContext context)
        {
            UserData userData = new UserData().GetUserData(context);
            _logger.LogDebug($"DuplicateRole called: {request} UserData : " + "{" + $"User = {userData.User}, Application = {userData.Application}" + "}");

            try
            {
                Role role = await _repo.DuplicateRoleAsync(request, userData);
                return new RoleResponse { Result = new Result { Status = Status.Ok }, Role = role };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new RoleResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        public override async Task<RoleRightsResponse> GetRoleRights(GetRoleRightsRequest request, ServerCallContext context)
        {
            UserData userData = new UserData().GetUserData(context);
            _logger.LogDebug($"GetRoleRights called: {request} UserData : " + "{" + $"User = {userData.User}, Application = {userData.Application}" + "}");

            try
            {
                RightsOfRole rights = await _repo.GetRoleRightsAsync(request, userData);
                return new RoleRightsResponse { Result = new Result { Status = Status.Ok }, Rights = rights };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new RoleRightsResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        public override async Task<RoleRightsResponse> SetRoleRight(SetRoleRightRequest request, ServerCallContext context)
        {
            UserData userData = new UserData().GetUserData(context);
            _logger.LogDebug($"SetRoleRight called: {request} UserData : " + "{" + $"User = {userData.User}, Application = {userData.Application}" + "}");

            try
            {
                RightsOfRole rights = await _repo.SetRoleRightAsync(request, userData);
                return new RoleRightsResponse { Result = new Result { Status = Status.Ok }, Rights = rights };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new RoleRightsResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        #endregion

        #region Субъекты

        public override async Task<ListSubjectResponse> GetListSubject(ListSubjectRequest request, ServerCallContext context)
        {
            UserData userData = new UserData().GetUserData(context);
            _logger.LogDebug($"GetListSubject called: {request} UserData : " + "{" + $"User = {userData.User}, Application = {userData.Application}" + "}");

            try
            {
                List<Subject> subjects = await _repo.GetListSubjectAsync(request, userData);
                return new ListSubjectResponse { Result = new Result { Status = Status.Ok }, Subjects = { subjects } };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new ListSubjectResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        public override async Task<SubjectSourcesResponse> GetSubjectSources(ListSubjectRequest request, ServerCallContext context)
        {
            UserData userData = new UserData().GetUserData(context);
            _logger.LogDebug($"GetSubjectSources called: {request} UserData : " + "{" + $"User = {userData.User}, Application = {userData.Application}" + "}");

            try
            {
                SubjectSourcesResponse response = await _repo.GetSubjectSourcesAsync(request, userData);
                response.Result = new Result { Status = Status.Ok };
                return response;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new SubjectSourcesResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        public override async Task<SubjectResponse> SaveSubject(SaveSubjectRequest request, ServerCallContext context)
        {
            UserData userData = new UserData().GetUserData(context);
            _logger.LogDebug($"SaveSubject called: {request} UserData : " + "{" + $"User = {userData.User}, Application = {userData.Application}" + "}");

            try
            {
                Subject subject = await _repo.SaveSubjectAsync(request, userData);
                return new SubjectResponse { Result = new Result { Status = Status.Ok }, Subject = subject };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new SubjectResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        public override async Task<BoolResponse> DeleteSubject(SubjectRequest request, ServerCallContext context)
        {
            UserData userData = new UserData().GetUserData(context);
            _logger.LogDebug($"DeleteSubject called: {request} UserData : " + "{" + $"User = {userData.User}, Application = {userData.Application}" + "}");

            try
            {
                await _repo.DeleteSubjectAsync(request, userData);
                return new BoolResponse { Result = new Result { Status = Status.Ok }, Response = true };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new BoolResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        public override async Task<SubjectRolesResponse> GetSubjectRoles(SubjectRequest request, ServerCallContext context)
        {
            UserData userData = new UserData().GetUserData(context);
            _logger.LogDebug($"GetSubjectRoles called: {request} UserData : " + "{" + $"User = {userData.User}, Application = {userData.Application}" + "}");

            try
            {
                List<SubjectRole> roles = await _repo.GetSubjectRolesAsync(request, userData);
                return new SubjectRolesResponse { Result = new Result { Status = Status.Ok }, Roles = { roles } };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new SubjectRolesResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        public override async Task<SubjectResponse> SetSubjectRole(SetSubjectRoleRequest request, ServerCallContext context)
        {
            UserData userData = new UserData().GetUserData(context);
            _logger.LogDebug($"SetSubjectRole called: {request} UserData : " + "{" + $"User = {userData.User}, Application = {userData.Application}" + "}");

            try
            {
                Subject subject = await _repo.SetSubjectRoleAsync(request, userData);
                return new SubjectResponse { Result = new Result { Status = Status.Ok }, Subject = subject };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new SubjectResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        public override async Task<ListSubjectResponse> SetSubjectsScope(SetSubjectsScopeRequest request, ServerCallContext context)
        {
            UserData userData = new UserData().GetUserData(context);
            _logger.LogDebug($"SetSubjectsScope called: {request} UserData : " + "{" + $"User = {userData.User}, Application = {userData.Application}" + "}");

            try
            {
                List<Subject> subjects = await _repo.SetSubjectsScopeAsync(request, userData);
                return new ListSubjectResponse { Result = new Result { Status = Status.Ok }, Subjects = { subjects } };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new ListSubjectResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        public override async Task<RoleRightsResponse> GetSubjectRights(SubjectRequest request, ServerCallContext context)
        {
            UserData userData = new UserData().GetUserData(context);
            _logger.LogDebug($"GetSubjectRights called: {request} UserData : " + "{" + $"User = {userData.User}, Application = {userData.Application}" + "}");

            try
            {
                RightsOfRole rights = await _repo.GetSubjectRightsAsync(request, userData);
                return new RoleRightsResponse { Result = new Result { Status = Status.Ok }, Rights = rights };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new RoleRightsResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        #endregion

        #region Права пользователя

        public override async Task<UserRightsResponse> GetUserRights(UserRightsRequest request, ServerCallContext context)
        {
            UserData userData = new UserData().GetUserData(context);
            _logger.LogDebug($"GetUserRights called: {request} UserData : " + "{" + $"User = {userData.User}, Application = {userData.Application}" + "}");

            try
            {
                List<UserRight> rights = await _repo.GetUserRightsAsync(request.Codes, userData);
                return new UserRightsResponse { Result = new Result { Status = Status.Ok }, Rights = { rights } };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new UserRightsResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        public override async Task<DocumentRightsResponse> GetDocumentRights(DocumentRightsRequest request, ServerCallContext context)
        {
            UserData userData = new UserData().GetUserData(context);
            _logger.LogDebug($"GetDocumentRights called: {request} UserData : " + "{" + $"User = {userData.User}, Application = {userData.Application}" + "}");

            try
            {
                List<UserRight> rights = await _repo.GetDocumentRightsAsync(request, userData);
                return new DocumentRightsResponse
                {
                    Result = new Result { Status = Status.Ok },
                    Value = rights.FirstOrDefault(r => r.Code.Length == 0)?.Value ?? 0,
                    Actions = { rights.Where(r => r.Code.Length > 0) }
                };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new DocumentRightsResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        public override async Task<AllowedWarehousesResponse> ListAllowedWarehouses(AllowedWarehousesRequest request, ServerCallContext context)
        {
            UserData userData = new UserData().GetUserData(context);
            _logger.LogDebug($"ListAllowedWarehouses called: {request} UserData : " + "{" + $"User = {userData.User}, Application = {userData.Application}" + "}");

            try
            {
                List<int> ids = await _repo.GetAllowedWarehousesAsync(request.Code, request.Value, userData);
                return new AllowedWarehousesResponse { Result = new Result { Status = Status.Ok }, Ids = { ids } };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new AllowedWarehousesResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        #endregion

    }
}
