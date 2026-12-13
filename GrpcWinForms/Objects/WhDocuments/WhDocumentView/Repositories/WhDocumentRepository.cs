using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.Contragent;
using GrpcCommonNet.Library.Geolocation;
using GrpcWinForms.Controls.CompanyDropDown;
using GrpcWinForms.GrpcUtils;
using GrpcWinForms.Objects.Stocks.Repositories;
using GrpcWinForms.Objects.WhDocuments.Models;
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace GrpcWinForms.Objects.WhDocuments.WhDocumentView.Repositories
{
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
        public static async Task<List<TreePlace>> GetPlaces(Place place)
        {
            try
            {
                if (place == null) place = new();
                List<GeoPlace> places = await StocksReposirory.GetGeoPlacesAsync(place);

                List<TreePlace> items = new List<TreePlace>();
                foreach (GeoPlace p in places)
                {
                    items.Add(new TreePlace()
                    {
                        Id = p.Id,
                        ParentId = p.ParentId,
                        Name = p.Place.Name
                    });
                }
                return items;

            }
            catch (Exception ex)
            {
                MessageBox.Show(ex.Message);
            }
            return new List<TreePlace>();
        }


        public static async Task<WhDocument> GetWhDocument(int id)
        {
            WhDocument whDocument = new WhDocument();

            return whDocument;
        }

        public static async Task<WhDocument> UpdateWhDocument(WhDocument whDocument)
        {
            WhDocument whDoc = new WhDocument();

            return whDoc;
        }

        public static async Task<WhDocument> SetStateWhDocument(WhDocument whDocument)
        {
            WhDocument whDoc = new WhDocument();

            return whDoc;
        }
    }
}
