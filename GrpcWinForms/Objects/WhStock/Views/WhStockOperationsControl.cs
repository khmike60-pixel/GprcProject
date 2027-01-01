using GrpcWinForms.Models;
using GrpcWinForms.Objects.WhDocuments.WhDocumentView;
using GrpcWinForms.Objects.WhStock.Models;
using GrpcWinForms.Objects.WhStock.Repositories;
using SmartLib;

namespace GrpcWinForms.Objects.WhStock.Views
{
    /// <summary>
    /// Панель формы остатков: из чего сложилась строка товара — операции за период с остатком после каждой
    /// и документы, которые занимали товар. Итоги совпадают со строкой товара. Двойной щелчок открывает документ.
    /// Перемещения внутри выбранного склада не показываются, как и в оборотах: их видно при отборе по месту.
    /// </summary>
    public partial class WhStockOperationsControl : UserControl
    {
        private int request;          // номер последнего запроса: ответы на старые отбрасываются

        public WhStockOperationsControl()
        {
            InitializeComponent();
        }

        /// <summary>Показывает операции товара с отбором формы; null — очищает панель.</summary>
        public async Task ShowProductAsync(WhStockRow? product, int placeId, DateTime from, DateTime to)
        {
            int current = ++request;
            if (product == null)
            {
                ShowRows(new List<WhStockOperationRow>(), new List<WhStockOperationRow>());
                return;
            }

            try
            {
                List<WhStockOperationRow> operations, reserves;
                using (Utils.Busy(this))
                    (operations, reserves) = await WhStockRepository.ListOperationsAsync(product.Id, placeId, from, to);
                if (current != request || IsDisposed) return;       // уже выбран другой товар

                ShowRows(WithTotals(product, operations), WithTotals(reserves));
            }
            catch (Exception ex)
            {
                if (current != request || IsDisposed) return;
                ShowRows(new List<WhStockOperationRow>(), new List<WhStockOperationRow>());
                MessageBox.Show(FindForm(), "Ошибка при получении операций: " + ex.Message, "Остатки", MessageBoxButtons.OK, MessageBoxIcon.Error);
            }
        }

        private void ShowRows(List<WhStockOperationRow> operations, List<WhStockOperationRow> reserves)
        {
            gridOperations.BindList(operations);
            gridReserves.BindList(reserves);
        }

        /// <summary>Остаток на начало, операции с остатком после каждой, остаток на конец.</summary>
        private static List<WhStockOperationRow> WithTotals(WhStockRow product, List<WhStockOperationRow> operations)
        {
            decimal balance = product.BeginStockQty;
            var rows = new List<WhStockOperationRow> { new() { Number = "На начало", BalanceQty = balance } };
            foreach (WhStockOperationRow row in operations)
            {
                balance += row.IncomeQty - row.OutcomeQty;
                row.BalanceQty = balance;
                rows.Add(row);
            }
            rows.Add(new WhStockOperationRow
            {
                Number = "На конец",
                IncomeQty = operations.Sum(o => o.IncomeQty),
                OutcomeQty = operations.Sum(o => o.OutcomeQty),
                BalanceQty = balance
            });
            return rows;
        }

        private static List<WhStockOperationRow> WithTotals(List<WhStockOperationRow> reserves)
        {
            if (reserves.Count == 0) return reserves;
            return reserves.Append(new WhStockOperationRow
            {
                Number = "Итого",
                BeginQty = reserves.Sum(r => r.BeginQty),
                EndQty = reserves.Sum(r => r.EndQty)
            }).ToList();
        }

        /// <summary>Открывает документ строки; право на просмотр проверяет сама форма документа.</summary>
        private void grid_DoubleClick(object? sender, EventArgs e)
        {
            if (sender is not SmartGrid grid || FindForm() is not { } owner) return;
            WhStockOperationRow? row = grid.ItemAt<WhStockOperationRow>(grid.MouseRow);
            if (row?.Document == null) return;                     // заголовок или итог
            try
            {
                WhDocumentFormFactory.Open(owner, row.Document, isNew: false);
            }
            catch (InvalidOperationException ex)
            {
                MessageBox.Show(owner, ex.Message, "Документ", MessageBoxButtons.OK, MessageBoxIcon.Warning);
            }
        }
    }
}
