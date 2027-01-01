using Grpc.Core;
using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.WhDocument;
using GrpcCommonNet.Service.Models;
using GrpcCommonNet.Service.Repository;
using Microsoft.AspNetCore.Authorization;
using Status = GrpcCommonNet.Library.Common.Status;

namespace GrpcCommonNet.Service.Services
{
    /// <summary>
    /// Складские документы. Create, Update и методы строк возвращают документ,
    /// перечитанный из БД после сохранения. Статусы — общие процедуры реестра (Doc_*).
    /// </summary>
    [Authorize]
    public class WhDocumentServiceImpl : WhDocumentServices.WhDocumentServicesBase
    {
        private readonly WhDocumentRepository _repo;
        private readonly ILogger<WhDocumentServiceImpl> _logger;

        public WhDocumentServiceImpl(WhDocumentRepository repo, ILogger<WhDocumentServiceImpl> logger)
        {
            _repo = repo;
            _logger = logger;
        }

        public override async Task<ListWhDocumentResponse> GetWhDocuments(WhDocumentFilterRequest request, ServerCallContext context)
        {
            UserData user = LogCall(nameof(GetWhDocuments), request, context);
            try
            {
                var (documents, view) = await _repo.GetListAsync(request, user);
                var response = new ListWhDocumentResponse { View = view };
                response.Documents.AddRange(documents);
                response.Result = new Result { Status = Status.Ok };
                return response;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new ListWhDocumentResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        public override async Task<WhDocumentResponse> GetWhDocument(WhDocumentRequest request, ServerCallContext context)
        {
            LogCall(nameof(GetWhDocument), request, context);
            try
            {
                var document = await _repo.GetByIdAsync(request.Id, request.FieldMask);
                return document == null
                    ? NotFound()
                    : new WhDocumentResponse { Result = new Result { Status = Status.Ok }, Document = document };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return Error(ex);
            }
        }

        public override async Task<WhDocumentResponse> CreateWhDocument(SaveWhDocumentRequest request, ServerCallContext context)
        {
            UserData user = LogCall(nameof(CreateWhDocument), request, context);
            try
            {
                if (request.Document == null)
                    return Error(new ArgumentException("Документ не передан"));
                var document = await _repo.CreateAsync(request.Document, user);
                return new WhDocumentResponse { Result = new Result { Status = Status.Ok }, Document = document };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return Error(ex);
            }
        }

        public override async Task<WhDocumentResponse> UpdateWhDocument(SaveWhDocumentRequest request, ServerCallContext context)
        {
            UserData user = LogCall(nameof(UpdateWhDocument), request, context);
            try
            {
                if (request.Document == null)
                    return Error(new ArgumentException("Документ не передан"));
                var document = await _repo.UpdateAsync(request.Document, request.FieldMask, user);
                return new WhDocumentResponse { Result = new Result { Status = Status.Ok }, Document = document };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return Error(ex);
            }
        }

        public override async Task<UndeletedIdsWhDocumentResponse> DeleteIdsWhDocument(DeleteIdsWhDocumentRequest request, ServerCallContext context)
        {
            LogCall(nameof(DeleteIdsWhDocument), request, context);
            try
            {
                var response = new UndeletedIdsWhDocumentResponse();
                response.Undeleted.AddRange(await _repo.DeleteIdsAsync(request.Ids));
                response.Result = new Result { Status = Status.Ok };
                return response;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new UndeletedIdsWhDocumentResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        public override async Task<DocumentStatusInfoResponse> GetWhDocumentStatus(DocumentStatusRequest request, ServerCallContext context)
        {
            LogCall(nameof(GetWhDocumentStatus), request, context);
            try
            {
                var info = await _repo.GetStatusAsync(request.DocumentId, request.ViewTypeId);
                return new DocumentStatusInfoResponse { Result = new Result { Status = Status.Ok }, Info = info };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new DocumentStatusInfoResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        public override async Task<DocumentStatusInfoResponse> SetWhDocumentStatus(SetStatusRequest request, ServerCallContext context)
        {
            UserData user = LogCall(nameof(SetWhDocumentStatus), request, context);
            try
            {
                var info = await _repo.SetStatusAsync(request, user);
                return new DocumentStatusInfoResponse { Result = new Result { Status = Status.Ok }, Info = info };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new DocumentStatusInfoResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        public override async Task<CheckWhDocumentStatusResponse> CheckWhDocumentStatus(CheckWhDocumentStatusRequest request, ServerCallContext context)
        {
            LogCall(nameof(CheckWhDocumentStatus), request, context);
            try
            {
                var response = new CheckWhDocumentStatusResponse { Result = new Result { Status = Status.Ok } };
                response.Items.AddRange(await _repo.CheckStatusAsync(request.DocumentId, request.ToStatusId, request.StatusDate));
                return response;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new CheckWhDocumentStatusResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        public override async Task<ListWhStockResponse> ListWhStock(ListWhStockRequest request, ServerCallContext context)
        {
            UserData user = LogCall(nameof(ListWhStock), request, context);
            try
            {
                var (items, hasReserved, confirmedAt) = await _repo.ListStockAsync(request.LocationId, request.NameCode, request.OnlyPresent,
                    request.DateFrom, request.DateTo, request.ByLocation, user);
                var response = new ListWhStockResponse { Result = new Result { Status = Status.Ok }, HasReserved = hasReserved, ConfirmedAt = confirmedAt };
                response.Items.AddRange(items);
                return response;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new ListWhStockResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        public override async Task<ListWhStockOperationsResponse> ListWhStockOperations(ListWhStockOperationsRequest request, ServerCallContext context)
        {
            UserData user = LogCall(nameof(ListWhStockOperations), request, context);
            try
            {
                return await _repo.ListStockOperationsAsync(request, user);
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new ListWhStockOperationsResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        /// <summary>Перенос подтверждённых остатков; право на действие проверяет клиент.</summary>
        public override async Task<TransferWhStockResponse> TransferWhStock(TransferWhStockRequest request, ServerCallContext context)
        {
            UserData user = LogCall(nameof(TransferWhStock), request, context);
            try
            {
                return await _repo.TransferStockAsync(request.Date, user);
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new TransferWhStockResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        public override async Task<WhDocumentResponse> CreateShipmentFromReserve(CreateShipmentFromReserveRequest request, ServerCallContext context)
        {
            UserData user = LogCall(nameof(CreateShipmentFromReserve), request, context);
            try
            {
                var document = await _repo.CreateShipmentAsync(request.ReserveId, user);
                return new WhDocumentResponse { Result = new Result { Status = Status.Ok }, Document = document };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return Error(ex);
            }
        }

        public override async Task<RevertWhDocumentStatusResponse> RevertWhDocumentStatus(RevertWhDocumentStatusRequest request, ServerCallContext context)
        {
            UserData user = LogCall(nameof(RevertWhDocumentStatus), request, context);
            try
            {
                var (updated, deleted) = await _repo.RevertStatusAsync(request.DocumentId, request.ExpectedStatusId, request.ExpectedCode, user);
                var response = new RevertWhDocumentStatusResponse { Result = new Result { Status = Status.Ok } };
                response.UpdatedIds.AddRange(updated);
                response.DeletedIds.AddRange(deleted);
                return response;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new RevertWhDocumentStatusResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        public override async Task<WhDocumentResponse> CreateWhDocumentLines(CreateWhDocumentLinesRequest request, ServerCallContext context)
        {
            UserData user = LogCall(nameof(CreateWhDocumentLines), request, context);
            try
            {
                var document = await _repo.AddLinesAsync(request.DocumentId, request.Lines, user);
                return new WhDocumentResponse { Result = new Result { Status = Status.Ok }, Document = document };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return Error(ex);
            }
        }

        public override async Task<WhDocumentResponse> UpdateWhDocumentLine(UpdateWhDocumentLineRequest request, ServerCallContext context)
        {
            UserData user = LogCall(nameof(UpdateWhDocumentLine), request, context);
            try
            {
                var document = await _repo.UpdateLineAsync(request.Line, request.FieldMask, user);
                return new WhDocumentResponse { Result = new Result { Status = Status.Ok }, Document = document };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return Error(ex);
            }
        }

        public override async Task<WhDocumentResponse> UpdateWhDocumentLines(UpdateWhDocumentLinesRequest request, ServerCallContext context)
        {
            UserData user = LogCall(nameof(UpdateWhDocumentLines), request, context);
            try
            {
                var document = await _repo.UpdateLinesAsync(request.DocumentId, request.Lines, request.FieldMask, user);
                return new WhDocumentResponse { Result = new Result { Status = Status.Ok }, Document = document };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return Error(ex);
            }
        }

        public override async Task<DeleteIdsWhDocumentLineResponse> DeleteIdsWhDocumentLine(DeleteIdsWhDocumentLineRequest request, ServerCallContext context)
        {
            UserData user = LogCall(nameof(DeleteIdsWhDocumentLine), request, context);
            try
            {
                var (document, undeleted) = await _repo.DeleteLinesAsync(request.DocumentId, request.Ids, user);
                var response = new DeleteIdsWhDocumentLineResponse { Result = new Result { Status = Status.Ok }, Document = document };
                response.Undeleted.AddRange(undeleted);
                return response;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, ex.Message);
                return new DeleteIdsWhDocumentLineResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
            }
        }

        private static WhDocumentResponse NotFound() =>
            new() { Result = new Result { Status = Status.NotFound, Message = "Документ не найден" } };

        private static WhDocumentResponse Error(Exception ex) =>
            new() { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };

        private UserData LogCall(string method, object request, ServerCallContext context)
        {
            UserData userData = new UserData().GetUserData(context);
            _logger.LogDebug($"{method} called: {request} UserData : " + "{" + $"User = {userData.User}, Application = {userData.Application}" + "}");
            return userData;
        }
    }
}
