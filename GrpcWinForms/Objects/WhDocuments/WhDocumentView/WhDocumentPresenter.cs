using Google.Protobuf.WellKnownTypes;
using GrpcCommonNet.Library.Common;
using GrpcWinForms.Objects.WhDocuments.Models;
using GrpcWinForms.Objects.WhDocuments.WhDocumentView.Repositories;

namespace GrpcWinForms.Objects.WhDocuments.WhDocumentView
{
    /// <summary>
    /// Общая логика формы складского документа: заполняет поля из документа
    /// и переносит введённые значения обратно при OK.
    /// </summary>
    public class WhDocumentPresenter
    {
        private readonly IWhDocumentEditView view;

        public WhDocumentPresenter(IWhDocumentEditView view)
        {
            this.view = view ?? throw new ArgumentNullException(nameof(view));

            this.view.ViewLoaded += OnViewLoaded;
            this.view.OkClicked += OnOkClicked;
            this.view.CancelClicked += (s, e) => this.view.CloseWithResult(System.Windows.Forms.DialogResult.Cancel);
        }

        private async void OnViewLoaded(object? sender, EventArgs e)
        {
            WhDocument document = view.Document ??= new WhDocument();

            view.NumberText = document.Number ?? string.Empty;
            view.DocumentDate = ToLocal(document.Date) ?? (view.IsNew ? DateTime.Today : null);
            view.OperationDate = ToLocal(document.DateOperation) ?? (view.IsNew ? DateTime.Now : null);
            view.Sender = document.ContragentFrom;
            view.Recipient = document.ContragentTo;

            view.CddSender.GetDataSourceFuncAsync = WhDocumentRepository.LoadOurCompany;
            view.CddRecipient.GetDataSourceFuncAsync = WhDocumentRepository.LoadCompany;

            switch (view.GetType().Name)
            {
                case string s when s.Contains("Out"):
                    break;
                case string s when s.Contains("Input"):
                    break;
            }


            List<TreePlace> itemsFrom = await WhDocumentRepository.GetPlaces(new Place() { Id = 401 });
            view.TbPlaceFrom.BuildTree(itemsFrom);
            TreePlace treeItemFrom = new TreePlace() { Id = 4, ParentId = 3, Name = "А. Каххара, 19/21 (Полиграфия)" }; // Текущее значение
            view.TbPlaceFrom.InitialNode = treeItemFrom;

            if (view.TbPlaceTo != null)
            {
                TreePlace treeItemTo = new TreePlace() { Id = -1, Name = "Отгрузка во вне" }; // Текущее значение
                List<TreePlace> itemsTo = await WhDocumentRepository.GetPlaces(new Place() { Id = -1 });
                itemsTo.Insert(0, new TreePlace() { Name = "Отгрузка во вне", Id = -1, ParentId = 0 });
                view.TbPlaceTo.BuildTree(itemsTo);
                view.TbPlaceTo.InitialNode = treeItemTo;
            }

        }

        private void OnOkClicked(object? sender, EventArgs e)
        {
            if (view.DocumentDate == null)
            {
                view.ShowMessage("Укажите дату документа.", "Проверка данных");
                return;
            }

            WhDocument document = view.Document;
            document.Number = view.NumberText.Trim();
            document.Date = ToTimestamp(view.DocumentDate);
            document.DateOperation = ToTimestamp(view.OperationDate);
            document.ContragentFrom = IsSet(view.Sender) ? view.Sender : null;
            document.ContragentTo = IsSet(view.Recipient) ? view.Recipient : null;

            view.Document = document;
            view.CloseWithResult(System.Windows.Forms.DialogResult.OK);
        }

        private static bool IsSet(Contragent? contragent) => contragent != null && contragent.Id > 0;

        private static DateTime? ToLocal(Timestamp? value) => value?.ToDateTime().ToLocalTime();

        private static Timestamp? ToTimestamp(DateTime? value) =>
            value == null ? null : Timestamp.FromDateTime(DateTime.SpecifyKind(value.Value, DateTimeKind.Local).ToUniversalTime());


    }
}
