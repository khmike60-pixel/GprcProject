using GrpcCommonNet.Library.Common;
using SmartLib;

namespace GrpcWinForms.Objects.Locations.Models
{
    /// <summary>
    /// Строка дерева формы «Склады и места хранения»: страна, город, склад или место хранения.
    /// Имена свойств совпадают с колонками грида (Name, TypeName, Code, Codes) — BuildTree заполняет их сам.
    /// </summary>
    public class WarehouseTreeItem : ITreeData
    {
        public int Id { get; set; }

        /// <summary>Родитель в дереве; 0 — корень (родителя нет в списке).</summary>
        public int ParentId { get; set; }

        public string Name { get; set; } = string.Empty;

        /// <summary>Тип записи для грида: «склад», «место»; у стран и городов — пусто.</summary>
        public string TypeName { get; set; } = string.Empty;

        /// <summary>Краткое обозначение (КО) склада или места хранения.</summary>
        public string Code { get; set; } = string.Empty;

        /// <summary>Полное краткое обозначение от склада: A-C-1.</summary>
        public string Codes { get; set; } = string.Empty;

        /// <summary>Запись места расположения (у корня «...» — null).</summary>
        public Location? Location { get; set; }

        public LocationType? Type => Location?.Type;

        /// <summary>
        /// Строки дерева по списку мест: родитель, которого нет в списке, становится корнем.
        /// </summary>
        public static List<WarehouseTreeItem> FromLocations(IEnumerable<Location> locations)
        {
            var list = locations.ToList();
            var ids = list.Select(l => l.Id).ToHashSet();
            return list.Select(l => new WarehouseTreeItem
            {
                Id = l.Id,
                ParentId = ids.Contains(l.ParentId) ? l.ParentId : 0,
                Name = l.Name,
                TypeName = TypeText(l.Type),
                Code = l.Type == LocationType.LocationWarehouse || l.Type == LocationType.LocationStorage ? l.Code : string.Empty,
                Codes = l.Type == LocationType.LocationStorage ? l.Codes : string.Empty,
                Location = l
            }).ToList();
        }

        /// <summary>«склад» для типа 2, «место» для типа 3, иначе пусто.</summary>
        public static string TypeText(LocationType type) => type switch
        {
            LocationType.LocationWarehouse => "склад",
            LocationType.LocationStorage => "место",
            _ => string.Empty
        };
    }
}
