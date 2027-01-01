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
    public class SubjectsService : ISubjectsService
    {
        private readonly string _dbName;

        public SubjectsService(string sourceDbName)
        {
            _dbName = sourceDbName;
        }

        public async Task<List<SubjectModel>> GetAsync()
        {
            ListSubjectResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Permission.GetListSubjectAsync(new ListSubjectRequest { DbName = _dbName }));
            Check(response.Result);
            return response.Subjects.Select(ToModel).ToList();
        }

        public async Task<(List<SubjectSourceModel> Users, List<SubjectSourceModel> Locations, List<SubjectSourceModel> OurCompanies)> GetSourcesAsync()
        {
            SubjectSourcesResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Permission.GetSubjectSourcesAsync(new ListSubjectRequest { DbName = _dbName }));
            Check(response.Result);
            return (ToModels(response.Users), ToModels(response.Locations), ToModels(response.OurCompanies));
        }

        public async Task<SubjectModel> SaveAsync(SubjectModel subject, int copyFromId = 0)
        {
            var request = new SaveSubjectRequest
            {
                DbName = _dbName,
                CopyFromId = copyFromId,
                Subject = new Subject
                {
                    Id = subject.Id,
                    User = new User { Id = subject.UserId },
                    LocationId = subject.LocationId,
                    OurCompanyId = subject.OurCompanyId,
                    IsAdmin = subject.IsAdmin
                }
            };
            SubjectResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Permission.SaveSubjectAsync(request));
            Check(response.Result);
            return ToModel(response.Subject);
        }

        public async Task<List<SubjectModel>> SetScopeAsync(IEnumerable<int> ids, int? locationId, int? ourCompanyId)
        {
            var request = new SetSubjectsScopeRequest
            {
                DbName = _dbName,
                SetLocation = locationId != null,
                LocationId = locationId ?? 0,
                SetOurCompany = ourCompanyId != null,
                OurCompanyId = ourCompanyId ?? 0
            };
            request.Ids.AddRange(ids);
            ListSubjectResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Permission.SetSubjectsScopeAsync(request));
            Check(response.Result);
            return response.Subjects.Select(ToModel).ToList();
        }

        public async Task DeleteAsync(int id)
        {
            BoolResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Permission.DeleteSubjectAsync(Request(id)));
            Check(response.Result);
        }

        public async Task<List<SubjectRoleModel>> GetRolesAsync(int subjectId)
        {
            SubjectRolesResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Permission.GetSubjectRolesAsync(Request(subjectId)));
            Check(response.Result);
            return response.Roles
                .Select(r => new SubjectRoleModel { Id = r.Role.Id, Name = r.Role.Name, IsAssigned = r.IsAssigned })
                .ToList();
        }

        public async Task<SubjectModel> SetRoleAsync(int subjectId, int roleId, bool assigned)
        {
            var request = new SetSubjectRoleRequest
            {
                DbName = _dbName,
                SubjectId = subjectId,
                RoleId = roleId,
                IsAssigned = assigned
            };
            SubjectResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Permission.SetSubjectRoleAsync(request));
            Check(response.Result);
            return ToModel(response.Subject);
        }

        public async Task<List<RoleRightTreeModel>> GetRightsAsync(int subjectId)
        {
            RoleRightsResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Permission.GetSubjectRightsAsync(Request(subjectId)));
            Check(response.Result);
            return response.Rights.Rights.Select(RolesService.ToModel).ToList();
        }

        public Task<List<RightValueValue>> GetLevelsAsync() => new RolesService(_dbName).GetLevelsAsync();

        private SubjectRequest Request(int id) => new() { DbName = _dbName, Id = id };

        private static SubjectModel ToModel(Subject subject) => new()
        {
            Id = subject.Id,
            UserId = subject.User?.Id ?? 0,
            UserName = string.IsNullOrEmpty(subject.User?.UserName) ? subject.User?.UserLogin ?? string.Empty : subject.User.UserName,
            Login = subject.User?.UserLogin ?? string.Empty,
            IsBlocked = subject.User?.UserIsBlocked ?? false,
            LocationId = subject.LocationId,
            LocationName = subject.LocationName,
            OurCompanyId = subject.OurCompanyId,
            OurCompanyName = subject.OurCompanyName,
            IsAdmin = subject.IsAdmin,
            RoleNames = subject.RoleNames
        };

        private static List<SubjectSourceModel> ToModels(IEnumerable<SubjectSource> items) =>
            items.Select(i => new SubjectSourceModel { Id = i.Id, Name = i.Name, Note = i.Note }).ToList();

        /// <summary>Ошибка сервера — исключение с его текстом. Пустой результат тоже ошибка.</summary>
        private static void Check(Result? result)
        {
            if (result == null) throw new InvalidOperationException("Сервер не вернул результат операции. Обновите сервер.");
            if (result.Status != Status.Ok) throw new InvalidOperationException(result.Message);
        }
    }
}
