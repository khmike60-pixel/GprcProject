using Grpc.Core;
using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.Product;
using GrpcCommonNet.Service.Models;
using GrpcCommonNet.Service.Repository;
using Microsoft.AspNetCore.Authorization;
using Status = GrpcCommonNet.Library.Common.Status;

[Authorize]
public class ProductServiceImpl : ProductServices.ProductServicesBase
{
    private readonly ProductRepository _repo;
    private readonly ILogger<ProductServiceImpl> _logger;

    public ProductServiceImpl(ProductRepository repo, ILogger<ProductServiceImpl> logger)
    {
        _repo = repo;
        _logger = logger;
    }

    #region Методы для иерархии
    public override  async Task<TreeCatalogResponse>  TreeCatalog(CatalogFilterRequest request, ServerCallContext context)
    {
        UserData userData = new UserData().GetUserData(context);
        _logger.LogDebug($"ListContragents called: {request} UserData : " + "{" + $"User = {userData.User}, Application = {userData.Application}" + "}");
        try
        {
            TreeCatalogResponse response =  new TreeCatalogResponse();
            List<CatalogLine>  catalogLines = await _repo.TreeAsync(request, userData);

            foreach (var catalogLine in catalogLines)
            {
                CatalogLine maskcatalogLine = new CatalogLine();
                if (request.FieldMask == null || request.FieldMask.Paths.Count == 0)
                    maskcatalogLine = catalogLine;
                else
                    request.FieldMask.Merge(catalogLine, maskcatalogLine);
                response.Catalog.Add(maskcatalogLine);
                response.Result = new Result { Status = Status.Ok };
            }
            return response;
        }
        catch (Exception ex)
        {
            _logger.LogError(ex, ex.Message);
            return new TreeCatalogResponse { Result = new Result { Status = Status.BadRequest } };
        }

    }

    #endregion

    #region  Методы  для "товаров"

    public override async Task<ListProductsResponse> ListProducts(ProductFilterRequest request, ServerCallContext context)
    {
        UserData userData = new UserData().GetUserData(context);
        _logger.LogDebug($"ListContragents called: {request} UserData : " + "{" + $"User = {userData.User}, Application = {userData.Application}" + "}");
        try
        {
            ListProductsResponse response = new ListProductsResponse();
            List<Product> productLines = await _repo.ListAsync(request, userData);
            foreach (var productLine in productLines)
            {
                Product maskProductLine = new Product();
                if (request.FieldMask == null || request.FieldMask.Paths.Count == 0)
                    maskProductLine = productLine;
                else
                    request.FieldMask.Merge(productLine, maskProductLine);
                response.Products.Add(maskProductLine);
            }
            response.Result = new Result { Status = Status.Ok };
            return response;
        }
        catch (Exception ex)
        {
            _logger.LogError(ex, ex.Message);
            return new ListProductsResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
        }
    }

    /// <summary>Товар по Id (для формы товара: с производителем и торговой маркой).</summary>
    public override async Task<ProductResponse> GetProduct(ProductRequest request, ServerCallContext context)
    {
        UserData userData = new UserData().GetUserData(context);
        _logger.LogDebug($"GetProduct called: {request} UserData : " + "{" + $"User = {userData.User}, Application = {userData.Application}" + "}");
        try
        {
            Product? product = await _repo.GetAsync(request.Id);
            if (product == null)
                return new ProductResponse { Result = new Result { Status = Status.NotFound, Message = "Товар не найден" } };
            return new ProductResponse { Product = product, Result = new Result { Status = Status.Ok } };
        }
        catch (Exception ex)
        {
            _logger.LogError(ex, ex.Message);
            return new ProductResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
        }
    }

    /// <summary>Создание товара в виде каталога; возвращает созданный товар.</summary>
    public override async Task<CreateProductResponse> CreateProduct(CreateProductRequest request, ServerCallContext context)
    {
        UserData userData = new UserData().GetUserData(context);
        _logger.LogDebug($"CreateProduct called: {request} UserData : " + "{" + $"User = {userData.User}, Application = {userData.Application}" + "}");
        try
        {
            int id = await _repo.CreateAsync(request.Product);
            Product? product = await _repo.GetAsync(id);
            return new CreateProductResponse { Product = product, Result = new Result { Status = Status.Ok } };
        }
        catch (Exception ex)
        {
            _logger.LogError(ex, ex.Message);
            return new CreateProductResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
        }
    }

    /// <summary>Изменение товара по маске полей; возвращает товар из БД.</summary>
    public override async Task<UpdateProductResponse> UpdateProduct(UpdateProductRequest request, ServerCallContext context)
    {
        UserData userData = new UserData().GetUserData(context);
        _logger.LogDebug($"UpdateProduct called: {request} UserData : " + "{" + $"User = {userData.User}, Application = {userData.Application}" + "}");
        try
        {
            await _repo.UpdateAsync(request.Product, request.FieldMask?.Paths);
            Product? product = await _repo.GetAsync(request.Product.Id);
            return new UpdateProductResponse { Product = product, Result = new Result { Status = Status.Ok } };
        }
        catch (Exception ex)
        {
            _logger.LogError(ex, ex.Message);
            return new UpdateProductResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
        }
    }

    /// <summary>Торговые марки (все или одного производителя).</summary>
    public override async Task<ListTrademarksResponse> ListTrademarks(TrademarkFilterRequest request, ServerCallContext context)
    {
        try
        {
            var response = new ListTrademarksResponse { Result = new Result { Status = Status.Ok } };
            response.Trademarks.AddRange(await _repo.ListTrademarksAsync(request.ProducerId));
            return response;
        }
        catch (Exception ex)
        {
            _logger.LogError(ex, ex.Message);
            return new ListTrademarksResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
        }
    }

    /// <summary>Производители для формы товара.</summary>
    public override async Task<ListProducersResponse> ListProducers(ProducerFilterRequest request, ServerCallContext context)
    {
        try
        {
            var response = new ListProducersResponse { Result = new Result { Status = Status.Ok } };
            response.Producers.AddRange(await _repo.ListProducersAsync());
            return response;
        }
        catch (Exception ex)
        {
            _logger.LogError(ex, ex.Message);
            return new ListProducersResponse { Result = new Result { Status = Status.BadRequest, Message = ex.Message } };
        }
    }

    #endregion
}
