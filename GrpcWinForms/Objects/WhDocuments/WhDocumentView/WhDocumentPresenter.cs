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

            bool hasPlaceFrom = false;
            bool hasPlaceTo = false;

            switch (view.GetType().Name)
            {
                case "RequestShipmentForm":
                    // Заявка на огрузку: склад отгрузки (откуда) нужен, склад поступления (куда) не нужен.
                    hasPlaceFrom = true; hasPlaceTo = false;
                    break;
                case "RequestInputForm":
                    // Заявка на поступление: склад отгрузки (откуда) не нужен, склад поступления (куда) нужен.
                    hasPlaceFrom = false; hasPlaceTo = true;
                    break;
                case "RequestReserveForm":
                    // Заявка на бронирование: склад отгрузки (откуда) нужен, склад поступления (куда) не нужен.
                    hasPlaceFrom = true; hasPlaceTo = false;
                    break;
                case "OrderOutputForm":
                    // Ордер на отгрузку: склад отгрузки (откуда) нужен, склад поступления (куда) не нужен.
                    hasPlaceFrom = true; hasPlaceTo = false;
                    break;
                case "OrderInputForm":
                    // Ордер на поступление: склад отгрузки (откуда) не нужен, склад поступления (куда) нужен.
                    hasPlaceFrom = false; hasPlaceTo = true;
                    break;

            }

            // Заполняем склад / место хранения отгрузки (откуда).
            if (hasPlaceFrom)
            {
                List<TreePlace> itemsFrom = await WhDocumentRepository.GetPlaces(new Location() { Id = 77 });
                view.TbPlaceFrom.BuildTree(itemsFrom);
                TreePlace treeItemFrom = new TreePlace() { Id = 77, ParentId = 401, Name = "Кичик Бешагач 86(Центральный офис)" }; // Текущее значение
                view.TbPlaceFrom.InitialNode = treeItemFrom;
            }
            else
            {
                TreePlace treeItemFrom = new TreePlace() { Id = -1, Name = "Во вне" }; // Текущее значение
                List<TreePlace> itemsFrom = await WhDocumentRepository.GetPlaces(new Location() { Id = -1 });
                itemsFrom.Insert(0, new TreePlace() { Name = "Во вне", Id = -1, ParentId = 0 });
                view.TbPlaceFrom.BuildTree(itemsFrom);
                view.TbPlaceFrom.InitialNode = treeItemFrom;
            }

            // Заполняем склад / место хранения поступления (куда).
            if (hasPlaceTo)
            {
                List<TreePlace> itemsTo = await WhDocumentRepository.GetPlaces(new Location() { Id = 77 });
                view.TbPlaceTo.BuildTree(itemsTo);
                TreePlace treeItemTo = new TreePlace() { Id = 77, ParentId = 401, Name = "Кичик Бешагач 86(Центральный офис)" }; // Текущее значение
                view.TbPlaceTo.InitialNode = treeItemTo;
            }
            else 
            { 
                TreePlace treeItemTo = new TreePlace() { Id = -1, Name = "Во вне" }; // Текущее значение
                List<TreePlace> itemsTo = await WhDocumentRepository.GetPlaces(new Location() { Id = -1 });
                itemsTo.Insert(0, new TreePlace() { Name = "Во вне", Id = -1, ParentId = 0 });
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
