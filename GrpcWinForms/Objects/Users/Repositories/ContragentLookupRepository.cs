using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.Contragent;
using GrpcWinForms.GrpcUtils;

namespace GrpcWinForms.Objects.Users.Repositories
{
    public class ContragentLookupRepository : IContragentLookupRepository
    {
        private const int PageSize = 10;

        public async Task<IReadOnlyList<Contragent>> SearchAsync(string text)
        {
            SearchRequest request = new SearchRequest()
            {
                Search = text ?? string.Empty,
                Paging = new Paging() { PageNumber = 1, PageSize = PageSize },
                FieldMask = new Google.Protobuf.WellKnownTypes.FieldMask { Paths = { "id", "name", "taxno" } }
            };

            ListContragentResponse response = await GrpcRetry.CallAsync(() =>
                GrpcClients.GrpcClients.Contragent.SearchListContragentAsync(request).ResponseAsync);

            return response.Contragents.ToList();
        }
    }
}
