using Google.Protobuf.WellKnownTypes;
using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.Contragent;
using GrpcCommonNet.Proto.Utils;
using GrpcWinForms.Controls.CompanyDropDown;
using GrpcWinForms.GrpcUtils;
using SmartLib;
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.ComponentModel.DataAnnotations;
using System.Linq;
using System.Reflection.Metadata.Ecma335;
using System.Text;
using System.Threading.Tasks;

namespace GrpcWinForms.Objects.WhDocuments.Repositories
{
    public static class WhDocumentsRepository
    {

        public static async Task<List<WhDocument>> GetWhDocuments(
                Period period,
                Contragent contragentTo,
                Contragent contragentFrom,
                Stock stockTo,
                Stock stockFrom,
                DocumentType type,
                string number)
        {
            // Пока сервиса складских документов нет — пустой список
            List<WhDocument> documents = new List<WhDocument>();

            return documents;
        }

        /// <summary>
        /// Сохранение складского документа (создание, если Id = 0, иначе изменение).
        /// Пока не реализовано: на сервере ещё нет таблиц и сервиса складских документов.
        /// </summary>
        public static Task<WhDocument> SaveAsync(WhDocument document) =>
            Task.FromException<WhDocument>(new NotSupportedException(
                "Сохранение складских документов пока не реализовано: на сервере ещё нет таблиц и сервиса складских документов."));

        public static async Task<List<StockLocal>> GetStockLocalsAsync(Stock stock)
        {
            List<StockLocal> locals = new List<StockLocal>();
            return locals;
        }

    };
        

    public class StockLocal
    {
        int Id { get; set; }
        string Name { get; set; }
        int ParentId { get; set; }
    }
}
