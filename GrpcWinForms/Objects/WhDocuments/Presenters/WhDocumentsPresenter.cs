using C1.Win.TreeView;
using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.Geolocation;
using GrpcWinForms.Controls.TreeBox;
using GrpcWinForms.Objects.DocumentTypes.Models;
using GrpcWinForms.Objects.DocumentTypes.Repositories;
using GrpcWinForms.Objects.WhDocuments.Models;
using GrpcWinForms.Objects.WhDocuments.Repositories;
using GrpcWinForms.Objects.WhDocuments.Views;
using GrpcWinForms.Objects.Stocks.Repositories;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace GrpcWinForms.Objects.WhDocuments.Presenters
{
    public class WhDocumentsPresenter
    {
        private IWhDocuments _view;

        public WhDocumentsPresenter(IWhDocuments view)
        {
            _view = view ?? throw new ArgumentNullException(nameof(view));
        }

        public async void LoadWhDocuments()
        {
            try
            {
                var operations = await WhDocumentsRepository.GetWhDocuments(
                    _view.Period.Period,
                    _view.ContragentTo,
                    _view.ContragentFrom,
                    _view.StockTo,
                    _view.StockFrom,
                    _view.Type,
                    _view.Number);


                _view.Operations = new System.ComponentModel.BindingList<StockOperation>(operations.ToList());
            }
            catch (Exception ex)
            {
                MessageBox.Show(ex.Message);
            }
        }

        /// <summary>
        /// Возвращает список мест хранения в виде дерева (TreePlace) на основе переданного объекта Place.
        /// </summary>
        /// <param name="place">Объект Place, для которого необходимо получить список всех вложенных мест хранения.</param>
        /// <returns>Список объектов TreePlace, представляющих дерево мест хранения от объекта Place.</returns>
        public async Task<List<TreePlace>> GetPlace(Place place)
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

            } catch (Exception ex)
            {
                MessageBox.Show(ex.Message);
            }
            return new List<TreePlace>();
        }

        public async Task<List<TreeWhDocType>> GetWhDocTypes(DocumentType type)
        {
            try
            {
                if (type == null) type = new() { Code = "WhDocuments" };
                List<TreeDocumentType> items = (await new DocumentTypesRepository().GetBranchAsync(type.Code, DocumentTypeFieldMasks.Tree))
                    .Select(TreeDocumentType.From).ToList();
                List<TreeWhDocType> whDocTypes = new List<TreeWhDocType>();
                foreach (TreeDocumentType item in items)
                {
                    whDocTypes.Add(new TreeWhDocType
                    {
                        Id = item.Id,
                        ParentId = item.ParentId,
                        Name = item.Name,
                        DocumentType = new DocumentType
                        {
                            Id = item.Id,
                            Parent = item.Parent,
                            Code = item.Code,
                            Name = item.Name
                        }
                    });
                }
                return whDocTypes;

            }
            catch (Exception ex)
            {
                MessageBox.Show(ex.Message);
            }
            return new List<TreeWhDocType>();
        }

        public async Task<List<TreeWhDocType>> GetChildsWhDocTypes(DocumentType type)
        {
            try
            {
                if (type == null) type = new() { Code = "WhDocuments" };
                List<TreeDocumentType> items = (await new DocumentTypesRepository().GetChildsAsync(type.Code, DocumentTypeFieldMasks.Tree))
                    .Select(TreeDocumentType.From).ToList();
                List<TreeWhDocType> whDocTypes = new List<TreeWhDocType>();
                foreach (TreeDocumentType item in items)
                {
                    whDocTypes.Add(new TreeWhDocType
                    {
                        Id = item.Id,
                        ParentId = item.ParentId,
                        Name = item.Name,
                        DocumentType = new DocumentType
                        {
                            Id = item.Id,
                            Parent = item.Parent,
                            Code = item.Code,
                            Name = item.Name
                        }
                    });
                }
                return whDocTypes;

            }
            catch (Exception ex)
            {
                MessageBox.Show(ex.Message);
            }
            return new List<TreeWhDocType>();
        }

    }
}
