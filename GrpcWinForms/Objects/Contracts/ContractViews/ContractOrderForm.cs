using GrpcCommonNet.Library.Contract;

namespace GrpcWinForms.Objects.Contracts.ContractViews
{
    /// <summary>
    /// Наряд-заказ (тип ContractOrder). Пока повторяет стандартную форму контракта продажи;
    /// отличия добавлять здесь.
    /// </summary>
    public class ContractOrderForm : ContractSaleStandartForm
    {
        public ContractOrderForm()
        {
        }

        public ContractOrderForm(Contract contract) : base(contract)
        {
        }
    }
}
