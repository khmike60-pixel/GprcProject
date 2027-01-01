using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.Contragent;
using GrpcWinForms.Controls.CompanyDropDown;
using GrpcWinForms.Controls.PermissionManager;
using GrpcWinForms.GrpcUtils;
using GrpcWinForms.Objects.Locations.Repositories;
using GrpcWinForms.Objects.WhDocuments.Models;
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace GrpcWinForms.Objects.WhDocuments.WhDocumentView.Repositories
{
    /// <summary>
    /// Справочники для формы документа (организации, места хранения).
    /// Вызовы сервиса документов — в WhDocuments.Repositories.WhDocumentsRepository.
    /// </summary>
    public static class WhDocumentRepository
    {

        // Метод для контролов выбора Контрагентов (CompanyDropDownn)
        public static async Task<BindingList<Company>> LoadCompany(string filter)
        {
            SearchRequest searchRequest = new SearchRequest()
            {
                Search = filter,
                Paging = new Paging() { PageNumber = 1, PageSize = 10 }
            };

            searchRequest.FieldMask =
                new Google.Protobuf.WellKnownTypes.FieldMask() { Paths = { "id", "name", "taxno" } };

            ListContragentResponse searchResponse = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Contragent.SearchListContragentAsync(searchRequest).ResponseAsync);

            BindingList<Company> _contragents = new BindingList<Company>();
            foreach (Contragent item in searchResponse.Contragents)
            {
                _contragents.Add(new Company()
                {
                    Id = item.Id,
                    Name = item.Name,
                    TaxNo = item.Taxno
                });
            }
            return _contragents;
        }

        // Метод для контролов выбора Наших организаций (CompanyDropDownn)
        public static async Task<BindingList<Company>> LoadOurCompany(string filter)
        {
            ContragentFilterRequest request = new ContragentFilterRequest()
            {
                Name = filter, 
                Paging = new Paging() { PageNumber= 1, PageSize = 10 }
            };

            request.FieldMask =
                new Google.Protobuf.WellKnownTypes.FieldMask() { Paths = { "id", "name", "taxno" } };

            ListContragentResponse searchResponse = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Contragent.GetListOurCompanyAsync(request).ResponseAsync);

            BindingList<Company> _contragents = new BindingList<Company>();
            foreach (Contragent item in searchResponse.Contragents)
            {
                _contragents.Add(new Company()
                {
                    Id = item.Id,
                    Name = item.Name,
                    TaxNo = item.Taxno
                });
            }
            return _contragents;
        }

        /// <summary>
        /// Склады для выбора в документе. typeCode — тип документа (ордера): только склады, на которых пользователь
        /// может редактировать такие документы; null — все склады (другая сторона перемещения).
        /// current — склад документа: остаётся в списке, даже если он пользователю недоступен.
        /// </summary>
        public static async Task<List<TreePlace>> GetWarehousesAsync(string? typeCode, Location? current)
        {
            try
            {
                List<Location> places = await LocationsRepository.GetWarehousesAsync();
                if (typeCode != null)
                {
                    HashSet<int> allowed = await Rights.WarehousesAsync(Rights.CodeOf(typeCode), Rights.Edit);
                    places = places.Where(p => allowed.Contains(p.Id) || p.Id == current?.Id).ToList();
                }

                HashSet<int> ids = places.Select(p => p.Id).ToHashSet();
                return places.Select(p => new TreePlace
                {
                    Id = p.Id,
                    ParentId = ids.Contains(p.ParentId) ? p.ParentId : 0,
                    Name = p.Name
                }).ToList();
            }
            catch (Exception ex)
            {
                // Показывает ошибку презентер (view.ShowMessage)
                throw new Exception("Ошибка при получении складов: " + ex.Message, ex);
            }
        }

    }
}
