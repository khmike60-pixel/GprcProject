using C1.Win.Input;
using GrpcCommonNet.Library.Common;
using GrpcWinForms.Controls.CompanyDropDown;
using GrpcWinForms.Objects.Test;
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace GrpcWinForms.Objects.Contragents.Components
{
    public partial class CompanyDropDown : C1DropDownControl
    {
        private Company selectedItem = new Company();
        public Company SelectedItem {  get { return selectedItem; } }

        public Contragent SelectedCompany {
            get { return new Contragent()
            {
                Id = selectedItem.Id,
                Name = selectedItem.Name,
                Taxno = selectedItem.TaxNo
            }; }
            set
            {
                selectedItem =  new Company(){ Id = value.Id, TaxNo = value.Taxno, Name = value.Name };
                if (selectedItem != null)
                {
                    Text = selectedItem.Name;
                }
                else
                {
                    Text = string.Empty;
                }
            }
        }

        // Делегат: принимает string (вход), возвращает BindingList<Company> (выход)
        private Func<string, BindingList<Company>>? _getDataSourceFunc;
        public Func<string, BindingList<Company>>? GetDataSourceFunc
        {
            get => _getDataSourceFunc;
            set
            {
                _getDataSourceFunc = value;
                // Если делегат установлен и Control инициализирован — обновляем данные
                if (_getDataSourceFunc != null && this.Control != null)
                {
                    try
                    {
                        SmartLib.SmartGrid grid = ((CompanyDropDownForm)Control).smart1;

                        grid.DataSource = UpdateGridData(this.Text ?? string.Empty);
                    }
                    catch
                    {
                        // Игнорируем ошибки инициализации Control в редких сценариях
                    }
                }
            }
        }

        private const int DebounceMs = 250;
        private int loadRequestId;
        private Task pendingTask = Task.CompletedTask;

        // Асинхронный источник данных. Предпочтительнее синхронного GetDataSourceFunc:
        // не блокирует интерфейс, запросы при вводе текста группируются (debounce), устаревшие ответы отбрасываются.
        private Func<string, Task<BindingList<Company>>>? _getDataSourceFuncAsync;

        [Browsable(false)]
        [DesignerSerializationVisibility(DesignerSerializationVisibility.Hidden)]
        public Func<string, Task<BindingList<Company>>>? GetDataSourceFuncAsync
        {
            get => _getDataSourceFuncAsync;
            set
            {
                _getDataSourceFuncAsync = value;
                if (value != null && Control != null)
                    pendingTask = RefreshGridAsync(Text ?? string.Empty, debounce: false);
            }
        }

        /// <summary>Завершение текущей асинхронной загрузки/проверки (например, после потери фокуса).</summary>
        public Task WhenIdleAsync() => pendingTask;

        /// <summary>Задаёт выбранного контрагента (вызывается из выпадающей формы).</summary>
        internal void SetSelectedItem(Company company)
        {
            selectedItem = company;
            Text = company.Name;
        }

        /// <summary>
        /// Загружает список через асинхронный источник и применяет его к таблице.
        /// Возвращает null, если запрос устарел (после него запущен другой) или завершился ошибкой.
        /// </summary>
        private async Task<BindingList<Company>?> RefreshGridAsync(string filterText, bool debounce)
        {
            var loader = _getDataSourceFuncAsync;
            if (loader == null || Control is not CompanyDropDownForm dropDownForm)
                return null;

            int requestId = ++loadRequestId;
            try
            {
                if (debounce)
                {
                    await Task.Delay(DebounceMs);
                    if (requestId != loadRequestId || IsDisposed)
                        return null;
                }

                BindingList<Company> result = await loader(filterText);
                if (requestId != loadRequestId || IsDisposed)
                    return null;

                dropDownForm.Contragents = result;
                dropDownForm.smart1.DataSource = result;
                return result;
            }
            catch (Exception ex)
            {
                Debug.WriteLine($"CompanyDropDown: ошибка загрузки списка: {ex}");
                return null;
            }
        }

        // Метод внутри компонента, который запрашивает данные (синхронный источник)
        private BindingList<Company> UpdateGridData(string filterText)
        {
            BindingList<Company> result = new BindingList<Company>();
            SmartLib.SmartGrid grid = ((CompanyDropDownForm)Control).smart1;
            CompanyDropDownForm userControl = ((CompanyDropDownForm)Control);

            if (GetDataSourceFunc != null)
            {
                // Вызываем метод в форме и сразу получаем результат
                result = GetDataSourceFunc.Invoke(filterText);
                userControl.Contragents = result;
                // Передаем полученный список в ваш DropDownForm
                // grid.DataSource = result;
            }
            return result;
        }

        public CompanyDropDown()
        {
            InitializeComponent();
            if (LicenseManager.UsageMode == LicenseUsageMode.Designtime) return;
            UpdateGridData("");
        }

        public CompanyDropDown(IContainer container)
        {
            container.Add(this);

            InitializeComponent();
            if (LicenseManager.UsageMode == LicenseUsageMode.Designtime) return;
            UpdateGridData("");
        }


        private void CompanyDropDown_TextChanged(object sender, EventArgs e)
        {
            if (_getDataSourceFuncAsync != null)
            {
                pendingTask = RefreshGridAsync(Text, debounce: true);
                return;
            }

            SmartLib.SmartGrid grid = ((CompanyDropDownForm)Control).smart1;
            grid.DataSource = UpdateGridData(Text);
        }


        private void CompanyDropDown_CustomButtonClick(object sender, EventArgs e)
        {
            Text = "";
            selectedItem = new Company();
        }

        private void CompanyDropDown_Leave(object sender, EventArgs e)
        {
            pendingTask = ResolveOnLeaveAsync();
        }

        /// <summary>
        /// При потере фокуса сопоставляет введённый текст с контрагентом:
        /// единственное совпадение подставляется, иначе показывается сообщение и строка очищается.
        /// </summary>
        private async Task ResolveOnLeaveAsync()
        {
            try
            {
                if (Text == "" || Control is not CompanyDropDownForm userControl) return;

                // Контрагент уже выбран из списка — повторная проверка не нужна
                if (selectedItem.Id != 0 && selectedItem.Name == Text) return;

                if (userControl.ContragentSelected == null || userControl.ContragentSelected.Id != 0)
                {
                    string text = Text;
                    BindingList<Company>? found = _getDataSourceFuncAsync != null
                        ? await RefreshGridAsync(text, debounce: false)
                        : UpdateGridData(text);

                    // null — запрос устарел или завершился ошибкой; текст изменили пока шёл запрос
                    if (found == null || IsDisposed || Text != text) return;

                    if (found.Count == 1)
                    {
                        userControl.ContragentSelected = found[0];
                        selectedItem = found[0];
                        Text = selectedItem.Name;
                        return;
                    }
                }

                Control? parent = this.Parent;
                while (parent != null)
                {
                    if (parent is Form f)
                        break;
                    parent = parent.Parent;
                }
                Form? errForm = parent as Form;
                if (errForm == null) return;
                errForm.Activate();

                MessageBox.Show(errForm, String.Join(Environment.NewLine,
                    "Такой контрагент не найден!",
                    "Строка будет очищена."));
                this.Text = "";
            }
            catch (Exception ex)
            {
                Debug.WriteLine($"CompanyDropDown: ошибка проверки при потере фокуса: {ex}");
            }
        }

        private void CompanyDropDown_KeyPress(object sender, KeyPressEventArgs e)
        {
            // Если нажата клавиша Enter
            if (e.KeyChar == (char)Keys.Enter)
            {
                Control parent = this.Parent;
                bool isForm = false;
                while (parent.GetType().BaseType.Name.ToString() != "Form")
                    parent = parent.Parent;

                Form form = (Form)parent;
                this.SelectNextControl(form.ActiveControl, forward: true,
                       tabStopOnly: true, nested: true, wrap: true);

            }

        }

    }

}
