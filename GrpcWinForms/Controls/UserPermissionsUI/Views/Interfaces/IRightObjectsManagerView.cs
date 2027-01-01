using GrpcWinForms.Controls.UserPermissionsUI.Models;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace GrpcWinForms.Controls.UserPermissionsUI.Views.Interfaces
{
    public interface IRightObjectsManagerView
    {
        event Action OnLoad;
        event Action<RightObjectTreeModel> OnRefresh;
        event Action<int> OnAdd;
        /// <summary>Правка в ячейке: копия модели с новыми значениями.</summary>
        event Action<RightObjectTreeModel> OnEdit;
        event Action<RightObjectTreeModel> OnDelete;
        event Action<RightObjectTreeModel, RightObjectTreeModel> OnMove;

        void Show();
        void Refresh(IEnumerable<RightObjectTreeModel> data, RightObjectTreeModel selectedModel);

        /// <summary>Добавляет узел последним у его родителя и встаёт на него.</summary>
        void AddNode(RightObjectTreeModel model);

        /// <summary>Записывает модель в её узел, на месте.</summary>
        void UpdateNode(RightObjectTreeModel model);

        /// <summary>Возвращает в узел сохранённые значения (правка не удалась).</summary>
        void ResetNode(int id);

        void RemoveNode(int id);
    }
}
