using GrpcCommonNet.Library.Common;

namespace GrpcWinForms.Objects.WhDocuments.WhDocumentView
{
    /// <summary>
    /// Форма брони с кнопкой «Создать отгрузку» (заявка на бронь).
    /// WhDocumentPresenter обслуживает кнопку, если форма реализует этот интерфейс.
    /// </summary>
    public interface ICreateShipmentView
    {
        /// <summary>Доступность кнопки: только у исполненной брони.</summary>
        bool CreateShipmentEnabled { set; }

        event EventHandler? CreateShipmentClicked;
    }
}
