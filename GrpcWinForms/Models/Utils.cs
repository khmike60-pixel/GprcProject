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
using System.Runtime.CompilerServices;
using System.Text;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace GrpcWinForms.Models
{
    public static class Utils
    {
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
        /// Изменение формы курсора в зависимости от параметра busy.
        /// Если запросы могут идти одновременно или прерываться, используйте Busy: он не оставит курсор занятым.
        /// </summary>
        /// <param name="busy">
        /// true - форма в режиме занята. Не забудьте закрыть иные контролы. 
        /// false - форма открыта. Не забудьте открыть иные контролы.</param>
        /// <param name="sender">Укажите форму, которая меняет курсор. Обычно это текущая форма (this).</param>
        public static void SetBusy(bool busy, object sender)
        {
            if (BusyTarget(sender) is not { } target) return;
            busyStates.GetOrCreateValue(target).Flag = busy;
            ShowBusy(target);
        }

        /// <summary>
        /// Занятость на время одного запроса: using (Utils.Busy(view)) { ... }. Курсор освобождается, когда
        /// завершились все начатые запросы; повторный Dispose ничего не меняет.
        /// </summary>
        public static IDisposable Busy(object sender) => new BusyScope(BusyTarget(sender));

        private static readonly ConditionalWeakTable<Control, BusyState> busyStates = new();

        /// <summary>Занятость формы или грида.</summary>
        private sealed class BusyState
        {
            public bool Flag;               // SetBusy
            public int Scopes;              // незавершённые Busy
            public bool Guarded;            // для грида: курсор под наблюдением
            public bool IsBusy => Flag || Scopes > 0;
        }

        private sealed class BusyScope : IDisposable
        {
            private Control? target;

            public BusyScope(Control? target)
            {
                this.target = target;
                if (target == null) return;
                busyStates.GetOrCreateValue(target).Scopes++;
                ShowBusy(target);
            }

            public void Dispose()
            {
                if (target == null) return;
                Control released = target;
                target = null;
                busyStates.GetOrCreateValue(released).Scopes--;
                ShowBusy(released);
            }
        }

        /// <summary>Чей курсор меняется: сам грид, иначе форма, на которой находится элемент.</summary>
        private static Control? BusyTarget(object? sender) => sender switch
        {
            SmartGrid grid => grid,
            ToolStripItem item => BusyTarget(item.GetCurrentParent()),
            System.Windows.Forms.Form form => form,
            Control control => BusyTarget(control.Parent),
            _ => null
        };

        private static bool IsBusy(Control? control) =>
            control != null && busyStates.TryGetValue(control, out BusyState? state) && state.IsBusy;

        private static void ShowBusy(Control target)
        {
            GuardGrids(target);
            target.Cursor = IsBusy(target) ? Cursors.WaitCursor : Cursors.Default;
            ReleaseGrids(target);
        }

        /// <summary>
        /// У границы колонки грид C1 запоминает текущий курсор и позже возвращает его. Если в этот момент форма
        /// была занята, он вернёт курсор ожидания, и тот останется над гридом. Такой курсор снимаем.
        /// </summary>
        private static void GuardGrids(Control control)
        {
            if (control is SmartGrid grid)
            {
                BusyState state = busyStates.GetOrCreateValue(grid);
                if (state.Guarded) return;
                state.Guarded = true;
                grid.CursorChanged += (s, e) => ReleaseCursor(grid);
                return;
            }
            foreach (Control child in control.Controls) GuardGrids(child);
        }

        private static void ReleaseGrids(Control control)
        {
            if (control is SmartGrid grid) ReleaseCursor(grid);
            else foreach (Control child in control.Controls) ReleaseGrids(child);
        }

        private static void ReleaseCursor(SmartGrid grid)
        {
            if (grid.Cursor == Cursors.WaitCursor && !IsBusy(grid) && !IsBusy(grid.FindForm()))
                grid.Cursor = Cursors.Default;
        }

    }
}
