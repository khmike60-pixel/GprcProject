using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.Contragent;
using GrpcWinForms.Controls.CompanyDropDown;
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

        // Метод получения доступных складов и мест расположений
        public static async Task<List<TreePlace>> GetPlaces(Location place)
        {
            try
            {
                List<Location> places = await LocationsRepository.GetWarehousesAsync(place?.Id ?? 0);

                List<TreePlace> items = new List<TreePlace>();
                foreach (Location p in places)
                {
                    items.Add(new TreePlace()
                    {
                        Id = p.Id,
                        ParentId = p.ParentId,
                        Name = p.Name
                    });
                }
                return items;

            }
            catch (Exception ex)
            {
                // Показывает ошибку презентер (view.ShowMessage)
                throw new Exception("Ошибка при получении мест хранения: " + ex.Message, ex);
            }
        }

    }
}
