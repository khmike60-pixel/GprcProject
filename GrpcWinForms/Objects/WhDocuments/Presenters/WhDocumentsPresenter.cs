using C1.Win.TreeView;
using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.Geolocation;
using GrpcWinForms.Controls.TreeBox;
using GrpcWinForms.Objects.DocumentTypes.Models;
using GrpcWinForms.Objects.DocumentTypes.Repositories;
using GrpcWinForms.Objects.WhDocuments.Models;
using GrpcWinForms.Objects.WhDocuments.Repositories;
using GrpcWinForms.Objects.WhDocuments.Views;
using GrpcWinForms.Objects.WhDocuments.WhDocumentView;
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

        /// <summary>Типы документов списка (ветка Type), с формой документа. Заполняется при загрузке дерева типов.</summary>
        private readonly List<DocumentType> _documentTypes = new();

        public WhDocumentsPresenter(IWhDocuments view)
        {
            _view = view ?? throw new ArgumentNullException(nameof(view));

            _view.CreateRequested += (s, e) => OnCreateRequested();
            _view.EditRequested += (s, e) => OnEditRequested();
            
        }

        #region Создание и редактирование документов

        /// <summary>
        /// Новый документ: если у ветки один тип с формой — сразу открывается его форма,
        /// если несколько — пользователь выбирает тип.
        /// </summary>
        private void OnCreateRequested()
        {
            List<DocumentType> types = _documentTypes.Where(WhDocumentFormFactory.HasForm).ToList();
            if (types.Count == 0)
            {
                _view.ShowMessage("Для документов этого вида не задана форма (поле «Форма» в справочнике типов документов).", "Новый документ");
                return;
            }

            if (types.Count == 1)
                CreateDocument(types[0]);
            else
                _view.ChooseDocumentType(types, CreateDocument);
        }

        private void CreateDocument(DocumentType type)
        {
            WhDocument? edited = _view.EditDocument(new WhDocument { Type = type }, isNew: true);
            if (edited != null) SaveDocument(edited);
        }

        /// <summary>Открывает документ текущей строки в форме его типа.</summary>
        private void OnEditRequested()
        {
            WhDocument? current = _view.CurrentDocument;
            if (current == null)
            {
                _view.ShowMessage("Выберите документ.", "Редактирование");
                return;
            }

            // Полный тип (с формой) берём из загруженного дерева типов
            WhDocument document = current.Clone();
            document.Type = _documentTypes.FirstOrDefault(t => t.Id == current.Type?.Id) ?? current.Type;

            WhDocument? edited = _view.EditDocument(document, isNew: false);
            if (edited != null) SaveDocument(edited);
        }

        private async void SaveDocument(WhDocument document)
        {
            try
            {
                await WhDocumentsRepository.SaveAsync(document);
                LoadWhDocuments();
            }
            catch (Exception ex)
            {
                _view.ShowMessage(ex.Message, "Сохранение документа");
            }
        }

        #endregion

        public async void LoadWhDocuments()
        {
            try
            {
                var documents = await WhDocumentsRepository.GetWhDocuments(
                    _view.Period.Period,
                    _view.ContragentTo,
                    _view.ContragentFrom,
                    _view.StockTo,
                    _view.StockFrom,
                    _view.Type,
                    _view.Number);


                _view.Documents = new System.ComponentModel.BindingList<WhDocument>(documents.ToList());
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
                            Name = item.Name,
                            Form = item.Form ?? string.Empty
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

                // Типы этого списка — для создания и открытия документов
                _documentTypes.Clear();
                _documentTypes.AddRange(items.Select(i => new DocumentType
                {
                    Id = i.Id,
                    Parent = i.Parent,
                    Code = i.Code,
                    Name = i.Name,
                    Form = i.Form ?? string.Empty
                }));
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
                            Name = item.Name,
                            Form = item.Form ?? string.Empty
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
