using C1.Win.FlexGrid;
using Grpc.Core;
using GrpcCommonNet.Library.Contract;
using GrpcWinForms.Forms;
using GrpcWinForms.Objects.Contracts.Models;
using SmartLib;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Reflection;
using System.Text;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace GrpcWinForms.Models
{
    public static class Utils
    {
        /// <summary>
        /// Функция возвращает список "неудаленных" строк в gride.
        /// Используется при удалении записей по Ids.
        /// grid - сам grid
        /// data - список изображаемых данных в grid
        /// undeletedList - список не удаленных идентификаторов в данных (по умолчанию "Id")
        /// markedList - список помеченных строк в grid с учетом заголовков
        /// fieldNameId - наименование колонки идентификатора в гриде. По умолчанию "Id"
        /// </summary>
        /// <returns></returns>
        public static List<int> UndeleteList<T>(C1FlexGrid grid, System.ComponentModel.BindingList<T> data, List<int> undeletedlist, List<int> markedList, string fieldNameId = "Id")
        {
            List<int> _listGrid = new List<int>();

            _listGrid.AddRange(markedList); _listGrid.Sort(); // Делаем копию списка помеченных строки в гриде и сортируем

            for (int j = _listGrid.Count - 1; j >= 0; j--)
            {
                int index_grid = _listGrid[j];  // Номер помеченной строки в гриде

                int id = Convert.ToInt32(grid.Rows[index_grid][fieldNameId]);  // Значение иденификатора в колонке грида
                if (undeletedlist.IndexOf(id) == -1) // Если в списке неудаленных отсутствует, то
                {
                    int countData = grid.Rows.Count - grid.Rows.Fixed - grid.Footers.Descriptions.Count; // кол-во строк данных в гриде
                    int index_data = index_grid - grid.Rows.Fixed; // номер строки в данных (без заколовков)
                    if (index_data >= 0 && index_data < countData)
                    {
                        data.RemoveAt(index_data); // Удаляет элемент из данных
                        _listGrid.RemoveAt(j);    // Удаляктся элемент из помеченых

                    }
                }
            }
            return _listGrid;
        }

        /// <summary>
        /// Динамически создает экземпляр формы контракта по ее текстовому типу.
        /// </summary>
        /// <param name="contractId">Идентификатор контракта.</param>
        /// <param name="contractType">Полное имя класса формы (включая Namespace).</param>
        /// <returns>Экземпляр созданной формы или null в случае ошибки.</returns>
        public static ContractFormClass CreateForm(string contractType = "GrpcWinForms.Objects.Contracts.ContractViews.ContractStandartForm", Contract contract = null)
        {
            try
            {
                // Получаем тип формы по строковому имени
                Type formType = Type.GetType(contractType);

                // Проверяем, существует ли тип и является ли он формой
                if (formType != null && typeof(ContractFormClass).IsAssignableFrom(formType))
                {
                    ContractFormClass form = null;

                    // Попробуем найти конструктор с одним параметром Contrtact
                    ConstructorInfo ctorWithInt = formType.GetConstructor(new Type[] { typeof(Contract) });
                    if (ctorWithInt != null)
                    {
                        form = (ContractFormClass)ctorWithInt.Invoke(new object[] { contract });
                        return form;
                    }

                    // Попробуем стандартный конструктор
                    ConstructorInfo parameterlessCtor = formType.GetConstructor(Type.EmptyTypes);
                    if (parameterlessCtor != null)
                    {
                        form = (ContractFormClass)parameterlessCtor.Invoke(null);

                        // Если есть свойство Contract, попробуем установить его
                        PropertyInfo prop = formType.GetProperty("Contract", BindingFlags.Public | BindingFlags.Instance);
                        if (prop != null && prop.CanWrite && prop.PropertyType == typeof(Contract))
                        {
                            prop.SetValue(form, contract);
                        }

                        return form;
                    }
                    MessageBox.Show($"Ошибка: Для типа формы '{contractType}' не найден подходящий конструктор.", "Ошибка", MessageBoxButtons.OK, MessageBoxIcon.Error);
                    return null;
                }
                else
                {
                    MessageBox.Show($"Ошибка: Тип формы '{contractType}' не найден.", "Ошибка", MessageBoxButtons.OK, MessageBoxIcon.Error);
                    return null;
                }
            }
            catch (Exception ex)
            {
                MessageBox.Show($"Ошибка: {ex.Message}", "Ошибка", MessageBoxButtons.OK, MessageBoxIcon.Error);
                return null;
            }
        }

        /// <summary>
        /// Изменение форму курсора взависимости от параметра busy
        /// </summary>
        /// <param name="busy">
        /// true - форма в режиме занаята. Не забудьте закрыть иные контролы. 
        /// false - форма открыта. Не забудьте закрыть иные контролы.</param>
        /// <param name="sender">Укажите форму, которая меняет курсор. Обычно это текущая форма (this).</param>
        public static void SetBusy(bool busy, object sender)
        {
            switch (sender)
            {
                case Form form:
                    form.Cursor = busy ? Cursors.WaitCursor : Cursors.Default;
                    break;
                case SmartGrid grid:
                    grid.Cursor = busy ? Cursors.WaitCursor : Cursors.Default;
                    break;
                case ToolStripButton btn:
                    SetBusy(busy, btn.GetCurrentParent().Parent);
                    break;
                case Control control:
                    SetBusy(busy, control.Parent);
                    break;

            }
        }

    }
}
