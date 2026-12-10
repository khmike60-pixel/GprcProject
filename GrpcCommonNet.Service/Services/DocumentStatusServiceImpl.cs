using Grpc.Core;
using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.DocumentStatus;
using GrpcCommonNet.Service.Models;
using GrpcCommonNet.Service.Repository;
using Microsoft.AspNetCore.Authorization;
using Status = GrpcCommonNet.Library.Common.Status;

namespace GrpcCommonNet.Service.Services
{
    [Authorize]
    public class DocumentStatusServiceImpl : DocumentStatusServices.DocumentStatusServicesBase
    {
        private readonly DocumentStatusRepository _repo;
        private readonly ILogger<DocumentStatusServiceImpl> _logger;

        public DocumentStatusServiceImpl(DocumentStatusRepository repo, ILogger<DocumentStatusServiceImpl> logger)
        {
            _repo = repo;
            _logger = logger;
        }

        public override async Task<ListDocumentStatusResponse> GetDocumentStatuses(DocumentStatusFilterRequest request, ServerCallContext context)
        {
            LogCall(nameof(GetDocumentStatuses), request, context);

            try
            {
                var response = new ListDocumentStatusResponse();
                response.DocumentStatuses.AddRange(await _repo.GetByTypeAsync(request.DocumentTypeId));
                response.Result = new Result { Status = Status.Ok };
                return response;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new ListDocumentStatusResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        public override async Task<DocumentStatusResponse> CreateDocumentStatus(CreateDocumentStatusRequest request, ServerCallContext context)
        {
            LogCall(nameof(CreateDocumentStatus), request, context);

            try
            {
                DocumentStatus? created = await _repo.CreateAsync(request.DocumentStatus);
                return created == null
                    ? new DocumentStatusResponse { Result = new Result { Status = Status.NotFound, Message = "Статус документа не найден" } }
                    : new DocumentStatusResponse { Result = new Result { Status = Status.Ok }, DocumentStatus = created };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new DocumentStatusResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        public override async Task<DocumentStatusResponse> UpdateDocumentStatus(UpdateDocumentStatusRequest request, ServerCallContext context)
        {
            LogCall(nameof(UpdateDocumentStatus), request, context);

            try
            {
                DocumentStatus? updated = await _repo.UpdateAsync(request.DocumentStatus);
                return updated == null
                    ? new DocumentStatusResponse { Result = new Result { Status = Status.NotFound, Message = "Статус документа не найден" } }
                    : new DocumentStatusResponse { Result = new Result { Status = Status.Ok }, DocumentStatus = updated };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new DocumentStatusResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        public override async Task<UndeletedIdsDocumentStatusResponse> DeleteIdsDocumentStatus(DeleteIdsDocumentStatusRequest request, ServerCallContext context)
        {
            LogCall(nameof(DeleteIdsDocumentStatus), request, context);

            try
            {
                var response = new UndeletedIdsDocumentStatusResponse();
                response.Undeleted.AddRange(await _repo.DeleteIdsAsync(request.Ids));
                response.Result = new Result { Status = Status.Ok };
                return response;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new UndeletedIdsDocumentStatusResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        public override async Task<ListDocumentStatusTransitionResponse> GetDocumentStatusTransitions(DocumentStatusFilterRequest request, ServerCallContext context)
        {
            LogCall(nameof(GetDocumentStatusTransitions), request, context);

            try
            {
                var response = new ListDocumentStatusTransitionResponse();
                response.Transitions.AddRange(await _repo.GetTransitionsAsync(request.DocumentTypeId));
                response.Result = new Result { Status = Status.Ok };
                return response;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new ListDocumentStatusTransitionResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        public override async Task<ListDocumentStatusTransitionResponse> SetDocumentStatusTransitions(SetDocumentStatusTransitionsRequest request, ServerCallContext context)
        {
            LogCall(nameof(SetDocumentStatusTransitions), request, context);

            try
            {
                var response = new ListDocumentStatusTransitionResponse();
                response.Transitions.AddRange(await _repo.SetTransitionsAsync(request.FromStatusId, request.ToStatusIds));
                response.Result = new Result { Status = Status.Ok };
                return response;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new ListDocumentStatusTransitionResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        private void LogCall(string method, object request, ServerCallContext context)
        {
            UserData userData = new UserData().GetUserData(context);
            _logger.LogDebug($"{method} called: {request} UserData : " + "{" + $"User = {userData.User}, Application = {userData.Application}" + "}");
        }
    }
}
