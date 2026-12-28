using Google.Protobuf;
using Google.Protobuf.WellKnownTypes;
using GrpcCommonNet.Library.Common;
using System;
using System.Collections.Generic;
using System.Data;
using System.Data.Common;
using System.Linq;
using System.Net.Http.Headers;
using System.Text;
using System.Text.Json.Nodes;
using System.Threading.Tasks;

namespace GrpcCommonNet.Proto.Utils
{
    public static class MyConvert 
    {
        // Преобразования выполняются только в decimal. Через double терялась копейка:
        // 9292.63 * 100 = 929262.99..., после отбрасывания дробной части — 9292.62.

        public static Decimal ToDecimal(DecimalValue value)
        {
            if (value == null) return 0;
            return value.Units / Pow10(value.Scale);
        }

        /// <summary>Значение с округлением до scale знаков (половина — от нуля).</summary>
        public static DecimalValue ToDecimalValue(decimal? value, int scale = 2)
        {
            if (value == null) 
                return new DecimalValue { Units = 0, Scale = scale };
            decimal units = Math.Round(value.Value * Pow10(scale), 0, MidpointRounding.AwayFromZero);
            return new DecimalValue { Units = (long)units, Scale = scale };
        }

        public static DecimalValue ToDecimalValue(string? value, int scale = 2)
        {
            if (value == null || value == "") 
                return new DecimalValue { Units = 0, Scale = scale };
            return ToDecimalValue((decimal?)Convert.ToDecimal(value), scale);
        }

        private static decimal Pow10(int scale)
        {
            decimal result = 1m;
            for (int i = 0; i < scale; i++) result *= 10m;
            return result;
        }

        public static DecimalValue ToDecimalValueField(DbDataReader rdr, string fieldName, DataTable? schema = null)
        {
            if (string.IsNullOrEmpty(fieldName)) return new DecimalValue { };
            schema ??= rdr.GetSchemaTable();
            if (schema == null) return new DecimalValue { };

            for (int i = 0; i < schema.Rows.Count; i++)
            {
                DataRow row = schema.Rows[i];
                if (row["ColumnName"].ToString() == fieldName)
                {
                    if (rdr.IsDBNull(i)) break;
                    int scale = Convert.ToInt32(row["NumericScale"].ToString());
                    return ToDecimalValue((decimal?)Convert.ToDecimal(rdr.GetValue(i)), scale);
                }
            }
            return new DecimalValue { };
        }

        public static class ProtoConverter
        {
            public static DataNode ToNodeTree(Struct str, string rootName = "Root")
            {
                var root = new DataNode { Name = rootName };
                foreach (var field in str.Fields)
                {
                    root.Children.Add(ProcessValue(field.Key, field.Value));
                }
                return root;
            }

            private static DataNode ProcessValue(string name, Value value)
            {
                var node = new DataNode { Name = name };

                switch (value.KindCase)
                {
                    case Value.KindOneofCase.StructValue:
                        foreach (var field in value.StructValue.Fields)
                            node.Children.Add(ProcessValue(field.Key, field.Value));
                        break;

                    case Value.KindOneofCase.ListValue:
                        int index = 0;
                        foreach (var item in value.ListValue.Values)
                            node.Children.Add(ProcessValue($"[{index++}]", item));
                        break;

                    default:
                        // String, Number, Bool, NullValue
                        node.Value = value.KindCase switch
                        {
                            Value.KindOneofCase.StringValue => value.StringValue,
                            Value.KindOneofCase.NumberValue => value.NumberValue,
                            Value.KindOneofCase.BoolValue => value.BoolValue,
                            Value.KindOneofCase.NullValue => null,
                            _ => null
                        };
                        break;
                }

                return node;
            }
        }

        public static Struct JsonToStruct(string  json)
        {
            if (string.IsNullOrWhiteSpace(json))
            {
                return new Struct();
            }

            try
            {
                // Ожидается, что root JSON — объект
                return JsonParser.Default.Parse<Struct>(json);
            }
            catch (Exception)
            {
                // Если не объект — попытаемся распарсить как Value и поместить в поле "value"
                try
                {
                    var val = JsonParser.Default.Parse<Value>(json);
                    var s = new Struct();
                    s.Fields["value"] = val;
                    return s;
                }
                catch (Exception ex)
                {
                    // В случае полной ошибки бросаем информативное исключение
                    throw new InvalidOperationException("Не удалось преобразовать JSON в Protobuf Struct/Value.", ex);
                }
            }
        }

    }

    public class DataNode
    {
        public required string Name { get; set; }
        public object? Value { get; set; }
        public List<DataNode> Children { get; set; } = new();

        // Вспомогательное свойство для проверки, лист это или ветка
        public bool IsLeaf => Children.Count == 0;
    }
}
