using GrpcCommonNet.Library.Contract;

namespace GrpcWinForms.Objects.Contracts.ContractViews
{
    /// <summary>
    /// Рамочный контракт (тип ContractFrame). Пока повторяет стандартную форму контракта продажи;
    /// отличия добавлять здесь.
    /// </summary>
    public class ContractFrameForm : ContractSaleStandartForm
    {
        public ContractFrameForm()
        {
        }

        public ContractFrameForm(Contract contract) : base(contract)
        {
        }
    }
}
