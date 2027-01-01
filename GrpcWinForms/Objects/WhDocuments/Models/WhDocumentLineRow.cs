using GrpcCommonNet.Library.Common;
using System.ComponentModel;

namespace GrpcWinForms.Objects.WhDocuments.Models
{
    /// <summary>
    /// Строка складского документа для грида (свойства совпадают с именами колонок).
    /// Цена без НДС: Сумма = Кол-во × Цена; НДС = Сумма × % / 100; Сумма с НДС = Сумма + НДС.
    /// Суммы округляются до 2 знаков и пересчитываются при изменении кол-ва, цены или % НДС.
    /// </summary>
    public class WhDocumentLineRow : INotifyPropertyChanged
    {
        /// <summary>Процент НДС новой строки.</summary>
        public const decimal DefaultVatPrc = 12m;

        public WhDocumentLine Line { get; }

        public event PropertyChangedEventHandler? PropertyChanged;

        public WhDocumentLineRow(WhDocumentLine line)
        {
            Line = line ?? throw new ArgumentNullException(nameof(line));
        }

        /// <summary>Новая строка по товару каталога: кол-во 1, цена 0, НДС по умолчанию.</summary>
        public static WhDocumentLineRow FromProduct(Product product, Unit? unit)
        {
            var line = new WhDocumentLine
            {
                Product = product,
                Name = string.IsNullOrWhiteSpace(product.NameOur) ? product.Name : product.NameOur
            };
            if (unit != null && unit.Id > 0) line.Unit = unit.Clone();
            var row = new WhDocumentLineRow(line);
            row.SetValues(1m, 0m, DefaultVatPrc);
            return row;
        }

        /// <summary>Новая строка по товару из остатков; место хранения заполняет вызывающий.</summary>
        public static WhDocumentLineRow FromStock(GrpcWinForms.Objects.WhStock.Models.WhStockRow stock) =>
            FromProduct(
                new Product { Id = stock.Id, Name = stock.Name, NameOur = stock.NameOur, ProducerCode = stock.ProducerCode },
                stock.UnitId > 0 ? new Unit { Id = stock.UnitId, Rem = stock.UnitName } : null);

        /// <summary>Копия строки (без Id и дат создания) — для «Скопировать».</summary>
        public WhDocumentLineRow Copy()
        {
            WhDocumentLine copy = Line.Clone();
            copy.Id = 0;
            copy.Audit = null;
            return new WhDocumentLineRow(copy);
        }

        public int Order
        {
            get => Line.Order;
            set { Line.Order = value; Changed(); }
        }

        public string Name
        {
            get => Line.Name;
            set { Line.Name = value?.Trim() ?? string.Empty; Changed(); }
        }

        public string Article => Line.Product?.ProducerCode ?? string.Empty;

        /// <summary>Место отбора (место хранения склада-отправителя); 0 — без места. Колонка с выбором из списка мест.</summary>
        public int PlaceFromId
        {
            get => Line.PlaceFrom?.Id ?? 0;
            set { Line.PlaceFrom = value > 0 ? new Location { Id = value, Type = LocationType.LocationStorage } : null; Changed(); }
        }

        /// <summary>Место приёмки (место хранения склада-получателя); 0 — без места.</summary>
        public int PlaceToId
        {
            get => Line.PlaceTo?.Id ?? 0;
            set { Line.PlaceTo = value > 0 ? new Location { Id = value, Type = LocationType.LocationStorage } : null; Changed(); }
        }
        public string Ikpu => Line.Product?.Ikpu ?? string.Empty;
        /// <summary>Единица измерения: полное название (Rem), если его нет — сокращение.</summary>
        public string Unit => Line.Unit == null ? string.Empty
            : !string.IsNullOrWhiteSpace(Line.Unit.Rem) ? Line.Unit.Rem : Line.Unit.Short;

        public decimal Quantity
        {
            get => ToDecimal(Line.Quantity);
            set => SetValues(value, Price, VatPrc);
        }

        public decimal Price
        {
            get => ToDecimal(Line.Price);
            set => SetValues(Quantity, value, VatPrc);
        }

        public decimal VatPrc
        {
            get => ToDecimal(Line.VatPrc);
            set => SetValues(Quantity, Price, value);
        }

        public decimal Amount => ToDecimal(Line.Amount);
        public decimal SumVat => ToDecimal(Line.SumVat);
        public decimal Sum => ToDecimal(Line.Sum);

        private void SetValues(decimal quantity, decimal price, decimal vatPrc)
        {
            if (quantity < 0) throw new ArgumentException("Количество не может быть отрицательным");
            if (price < 0) throw new ArgumentException("Цена не может быть отрицательной");
            if (vatPrc < 0 || vatPrc >= 100) throw new ArgumentException("Процент НДС — от 0 до 100");

            decimal amount = Math.Round(quantity * price, 2, MidpointRounding.AwayFromZero);
            decimal sumVat = Math.Round(amount * vatPrc / 100m, 2, MidpointRounding.AwayFromZero);

            Line.Quantity = ToValue(quantity);
            Line.Price = ToValue(price);
            Line.VatPrc = ToValue(vatPrc);
            Line.Amount = ToValue(amount);
            Line.SumVat = ToValue(sumVat);
            Line.Sum = ToValue(amount + sumVat);
            Changed();
        }

        private void Changed() => PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(string.Empty));

        // Точное преобразование (без double): DecimalValue хранит Units и Scale
        private static decimal ToDecimal(DecimalValue? value)
        {
            if (value == null) return 0m;
            decimal result = value.Units;
            for (int i = 0; i < value.Scale; i++) result /= 10m;
            return result;
        }

        private static DecimalValue ToValue(decimal value, int scale = 2)
        {
            decimal units = Math.Round(value, scale, MidpointRounding.AwayFromZero);
            for (int i = 0; i < scale; i++) units *= 10m;
            return new DecimalValue { Units = (long)units, Scale = scale };
        }
    }
}
