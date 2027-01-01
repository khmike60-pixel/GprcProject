
using GrpcCommonNet.Library.Permission;
using GrpcWinForms.Controls.PermissionManager;
using GrpcWinForms.Controls.TaskBar;
using GrpcWinForms.Controls.UserPermissionsUI.Views.Forms;
using GrpcWinForms.GrpcUtils;
using GrpcWinForms.Models;
using GrpcWinForms.Objects;
using GrpcWinForms.Objects.Applications;
using GrpcWinForms.Objects.Banks.Forms;
using GrpcWinForms.Objects.Contracts.Forms;
using GrpcWinForms.Objects.Contragents.Components;
using GrpcWinForms.Objects.Contragents.Forms;
using GrpcWinForms.Objects.Currencies.Views;
using GrpcWinForms.Objects.Departaments;
using GrpcWinForms.Objects.Departaments.Forms;
using GrpcWinForms.Objects.DocumentTypes.Views.Forms;
using GrpcWinForms.Objects.Employees.Forms;
using GrpcWinForms.Objects.Locations.Views;
using GrpcWinForms.Objects.OurCompanies.Forms;
using GrpcWinForms.Objects.Products.ProductsForm;
using GrpcWinForms.Objects.SalePurchaseTypes.Forms;
using GrpcWinForms.Objects.WhDocuments.Views;
using GrpcWinForms.Objects.WhStock.Views;
using GrpcWinForms.Objects.Test;
using GrpcWinForms.Objects.Units.Forms;
using GrpcWinForms.Objects.Users;
using GrpcWinForms.Objects.Users.Forms;
using System;
using System.Threading.Tasks;
using System.Windows.Forms;
using System.Xml.Linq;
using GrpcCommonNet.Library.Common;
using GrpcWinForms.Objects.WhDocuments.WhDocumentView.Forms;

namespace GrpcWinForms.Forms
{

    public partial class MainForm : Form
    {
        private TaskBarOld _taskBar;

        public MainForm()
        {
            InitializeComponent();
            this.Text = $"Приложение {MainClass.AppName} ({MainClass.HostName})";
            IsMdiContainer = true;
            taskBar.AttachToMdiParent(this);

            InitializePermissions();

        }

        void InitializePermissions()
        {
            GlobalConfig.Enabled = true;
            GlobalConfig.LocalDataBase = "hubtrade";
            GlobalConfig.GlobalDataBase = "global_db";
            GlobalConfig.SubjectId = MainClass.User.Id;
        }

        #region Права в меню

        /// <summary>
        /// Пункты меню и их объекты прав — те же коды, с которыми открываются формы. Складские списки берут код
        /// из Tag (тип документа). Пункт, которого здесь нет, доступен всегда.
        /// </summary>
        private Dictionary<ToolStripMenuItem, string> MenuRights()
        {
            var codes = new Dictionary<ToolStripMenuItem, string>
            {
                // Общие справочники
                [ContragentsToolStripMenuItem] = GlobalRights.Contragents,                  // Контрагенты
                [ContragentsShortToolStripMenuItem] = GlobalRights.Contragents,             // Контрагенты краткая форма
                [OurCompanyToolStripMenuItem] = GlobalRights.OurCompanies,                  // Наши организации
                [BanksToolStripMenuItem] = GlobalRights.Banks,                              // Банки
                [DepartmentsToolStripMenuItem] = GlobalRights.Departments,                  // Подразделения
                [EmployeeToolStripMenuItem] = GlobalRights.Employees,                       // Сотрудники
                [ProductsToolStripMenuItem] = GlobalRights.Products,                        // Каталог товаров (номенклатура)
                [UnitsToolStripMenuItem] = GlobalRights.Units,                              // Единицы измерения
                [CurrenciesToolStripMenuItem] = GlobalRights.Currencies,                    // Справочник валют
                [RatesToolStripMenuItem] = GlobalRights.CurrencyRates,                      // Курсы валют ЦБ РУз
                [SalePurchaseTypesToolStripMenuItem] = GlobalRights.SalePurchaseTypes,      // Тип продажи ?
                [SalePurchaseRatesToolStripMenuItem] = GlobalRights.SalePurchaseRates,      // Курсы ?
                [LocationToolStripMenuItem] = GlobalRights.Locations,                       // Страны, городы, регионы
                [PlacesToolStripMenuItem] = GlobalRights.Warehouses,                        // Склады, места

                // Пользователи и приложения
                [UsersToolStripMenuItem] = GlobalRights.Users,                              // Глобальные  пользователи
                [ApplicationsToolStripMenuItem] = GlobalRights.Applications,                // Приложения
                [UsersOfAppToolStripMenuItem] = GlobalRights.ApplicationUsers,              // Пользователи приложений

                // Глобальные и локальные права
                [SubjectsRightsToolStripMenuItem] = GlobalRights.RightSubjects,             // Субъекты: Глобавльные права
                [RolesRightsToolStripMenuItem] = GlobalRights.Roles,                        // Роли: Глобавльные права
                [ObjectsRightsToolStripMenuItem] = GlobalRights.RightObjects,               // Объекты: Глобавльные права
                [LocalSubjectsToolStripMenuItem] = "LocalRightSubjects",                    // Субъекты: Локальные права
                [LocalRolesToolStripMenuItem] = "LocalRightRoles",                          // Роли: Локальные права
                [LocalObjectsToolStripMenuItem] = "LocalRightObjects",                      // Объекты: Локальные права

                // Контракты и типы документов
                [AllContrtactsToolStripMenuItemAllContrtacts] = GrpcWinForms.Controls.PermissionManager.Rights.CodeOf("Contracts"),
                [типыКонтрактовToolStripMenuItem] = DocumentTypesForm.Right,
                [WhDocumentTypesToolStripMenuItem] = DocumentTypesForm.Right,
                [DocumentTypesToolStripMenuItem] = DocumentTypesForm.Right,

                // Складские операции
                [WhStockToolStripMenuItem] = "WhStock"                                      // Складские операции ?
            };
            AddDocumentLists(StockOperationsToolStripMenuItem, codes);
            return codes;
        }

        private static void AddDocumentLists(ToolStripMenuItem group, Dictionary<ToolStripMenuItem, string> codes)
        {
            foreach (ToolStripMenuItem item in group.DropDownItems.OfType<ToolStripMenuItem>())
            {
                if (item.Tag is string type) codes[item] = GrpcWinForms.Controls.PermissionManager.Rights.CodeOf(type);
                AddDocumentLists(item, codes);
            }
        }

        /// <summary>
        /// Закрывает пункты меню, формы которых пользователю недоступны. Права читаются один раз, при входе.
        /// Не прочитались — меню остаётся открытым: форма всё равно проверяет право при открытии.
        /// </summary>
        private async Task ApplyMenuRightsAsync()
        {
            try
            {
                Dictionary<ToolStripMenuItem, string> codes = MenuRights();
                IReadOnlyDictionary<string, int> rights =
                    await GrpcWinForms.Controls.PermissionManager.Rights.GetAsync(codes.Values);
                if (IsDisposed) return;

                foreach ((ToolStripMenuItem item, string code) in codes)
                    item.Enabled = !rights.TryGetValue(code, out int right)
                        || right >= GrpcWinForms.Controls.PermissionManager.Rights.View;
                foreach (ToolStripMenuItem group in menuStrip1.Items.OfType<ToolStripMenuItem>()) CloseEmptyGroups(group);
            }
            catch (Exception ex)
            {
                System.Diagnostics.Debug.WriteLine("Права меню не прочитаны: " + ex.Message);
            }
        }

        /// <summary>Группа недоступна, если недоступны все её пункты.</summary>
        private static void CloseEmptyGroups(ToolStripMenuItem group)
        {
            List<ToolStripMenuItem> items = group.DropDownItems.OfType<ToolStripMenuItem>().ToList();
            if (items.Count == 0) return;
            foreach (ToolStripMenuItem item in items) CloseEmptyGroups(item);
            group.Enabled = items.Any(item => item.Enabled);
        }

        #endregion

        private async void MainForm_Load(object sender, EventArgs e)
        {
            using (Utils.Busy(this)) await ApplyMenuRightsAsync();

            try
            {
                GrpcWinForms.Controls.PermissionManager.GlobalConfig.Enabled = true;
                GrpcWinForms.Controls.PermissionManager.GlobalConfig.LocalDataBase = "hubtrade";
                GrpcWinForms.Controls.PermissionManager.GlobalConfig.GlobalDataBase = "global_db";

                GetSubjectsRequest request = new GetSubjectsRequest() { DbName = GlobalConfig.LocalDataBase };

                GetSubjectsResponse response = new();

                // Локальный субъект
                response = await GrpcRetry.CallAsync(() =>
                    GrpcClients.GrpcClients.Permission.GetSubjectsAsync(request));
                var localSubject = response.Subject;
                GrpcWinForms.Controls.PermissionManager.GlobalConfig.LocalSubjectId = response.Subject.Id;

                // Глобальный субъект
                request.DbName = GlobalConfig.GlobalDataBase;
                response = await GrpcRetry.CallAsync(() =>
                    GrpcClients.GrpcClients.Permission.GetSubjectsAsync(request));
                var globalSubject = response.Subject;
                GrpcWinForms.Controls.PermissionManager.GlobalConfig.GlobalSubjectId = response.Subject.Id;
            }
            catch (Exception ex)
            {
                MessageBox.Show("Субъект не найден");
            }

        }


        private void CurrenciesToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is CurrenciesForm) { child.Activate(); return; }
            }
            var f = new CurrenciesForm { MdiParent = this };
            f.ShowWithPermission(GlobalRights.Currencies);
        }

        private void UnitsToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is UnitsForm) { child.Activate(); return; }
            }
            var f = new UnitsForm { MdiParent = this };
            f.ShowWithPermission(GlobalRights.Units);

        }

        private void ApplicationsToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is ApplicationsForm) { child.Activate(); return; }
            }
            var f = new ApplicationsForm { MdiParent = this };
            f.ShowWithPermission(GlobalRights.Applications);

        }

        private void ContragentsToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is ContragentsForm) { child.Activate(); return; }
            }
            var f = new ContragentsForm { MdiParent = this };
            f.ShowWithPermission(GlobalRights.Contragents);

        }

        private void географияToolStripMenuItem_Click(object sender, EventArgs e)
        {

        }

        private void RatesToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is RatesForm) { child.Activate(); return; }
            }
            var f = new RatesForm { MdiParent = this };
            f.ShowWithPermission(GlobalRights.CurrencyRates);
        }

        private void ProductsToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is ProductsForm) { child.Activate(); return; }
            }
            var f = new ProductsForm { MdiParent = this };
            f.ShowWithPermission(GlobalRights.Products);
        }

        private void UsersOfAppToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is UsersAppForm) { child.Activate(); return; }
            }
            var f = new UsersAppForm { MdiParent = this };
            f.ShowWithPermission(GlobalRights.ApplicationUsers);
        }

        private void тестоваяФормаToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is TestLookup) { child.Activate(); return; }
            }
            var f = new TestLookup { MdiParent = this };
            f.Show();
        }

        private void DocumentTypesToolStripMenuItem_Click(object sender, EventArgs e)
        {
            string headCode = "";
            foreach (Form child in MdiChildren)
            {
                if (child is DocumentTypesForm && ((DocumentTypesForm)child).HeadCode == headCode) { child.Activate(); return; }
            }
            var f = new DocumentTypesForm { MdiParent = this, HeadCode = headCode };
            f.ShowWithPermission(DocumentTypesForm.Right);
        }

        private void ContractTypesToolStripMenuItem_Click(object sender, EventArgs e)
        {
            string headCode = "Contracts";
            foreach (Form child in MdiChildren)
            {
                if (child is DocumentTypesForm && ((DocumentTypesForm)child).HeadCode == headCode) { child.Activate(); return; }
            }
            var f = new DocumentTypesForm { MdiParent = this, HeadCode = "Contracts" };
            f.ShowWithPermission(DocumentTypesForm.Right);

        }

        private void DepartmentsToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is DepartamentsForm) { child.Activate(); return; }
            }
            var f = new DepartamentsForm { MdiParent = this };
            f.ShowWithPermission(GlobalRights.Departments);
        }

        private void OurCompanyToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is OurCompaniesForm) { child.Activate(); return; }
            }
            var f = new OurCompaniesForm { MdiParent = this };
            f.ShowWithPermission(GlobalRights.OurCompanies);

        }

        private void BanksToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is BanksForm) { child.Activate(); return; }
            }
            var f = new BanksForm { MdiParent = this };
            f.ShowWithPermission(GlobalRights.Banks);

        }

        private void EmployeeToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is EmployeesForm) { child.Activate(); return; }
            }
            var f = new EmployeesForm { MdiParent = this };
            f.ShowWithPermission(GlobalRights.Employees);
        }

        private void UsersToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is UsersForm) { child.Activate(); return; }
            }
            var f = new UsersForm { MdiParent = this };
            f.ShowWithPermission(GlobalRights.Users);
        }

        private void ContragentsShortToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is ContragentsShortForm) { child.Activate(); return; }
            }
            var f = new ContragentsShortForm { MdiParent = this };
            f.ShowWithPermission(GlobalRights.Contragents);

        }

        private void SalePurchaseTypesToolStripMenuItem_Click_2(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is SalePurchaseTypesForm) { child.Activate(); return; }
            }
            var f = new SalePurchaseTypesForm { MdiParent = this };
            f.ShowWithPermission(GlobalRights.SalePurchaseTypes);

        }

        private void SalePurchaseRatesToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is SalePurchaseRatesForm) { child.Activate(); return; }
            }
            var f = new SalePurchaseRatesForm { MdiParent = this };
            f.ShowWithPermission(GlobalRights.SalePurchaseRates);
        }

        private void AllContrtactsToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is ContractsForm) { child.Activate(); return; }
            }
            var f = new ContractsForm { MdiParent = this };
            f.ShowWithPermission(GrpcWinForms.Controls.PermissionManager.Rights.CodeOf("Contracts"));

        }

        private void WhDocumentTypesToolStripMenuItem_Click(object sender, EventArgs e)
        {
            string headCode = "WhDocuments";
            foreach (Form child in MdiChildren)
            {
                if (child is DocumentTypesForm && ((DocumentTypesForm)child).HeadCode == headCode) { child.Activate(); return; }
            }
            var f = new DocumentTypesForm { MdiParent = this, HeadCode = "WhDocuments" };
            f.ShowWithPermission(DocumentTypesForm.Right);

        }

        private void ContractTempatesToolStripMenuItem_Click(object sender, EventArgs e)
        {

        }

        private void InvoicesToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is Objects.Invoices.Views.InvoicesForm) { child.Activate(); return; }
            }
            var f = new Objects.Invoices.Views.InvoicesForm { MdiParent = this };
            f.Show();
        }

        private void LocationToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is Objects.Locations.Views.LocationsForm) { child.Activate(); return; }
            }
            var f = new Objects.Locations.Views.LocationsForm { MdiParent = this };
            f.ShowWithPermission(GlobalRights.Locations);

        }

        private void PlacesToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is Objects.Locations.Views.WarehousesForm) { child.Activate(); return; }
            }
            var f = new Objects.Locations.Views.WarehousesForm { MdiParent = this };
            f.ShowWithPermission(GlobalRights.Warehouses);
        }

        private void LocalObjectsToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is RightObjectsManagerForm { Scope.IsGlobal: false }) { child.Activate(); return; }
            }
            var f = new RightObjectsManagerForm("LocalRightObjects", GrpcWinForms.Controls.UserPermissionsUI.Models.RightsScope.Local) { MdiParent = this };
            f.ShowWithPermission("LocalRightObjects");

        }


        private void LocalSubjectsToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is SubjectsManagerForm { Scope.IsGlobal: false }) { child.Activate(); return; }
            }
            var f = new SubjectsManagerForm("LocalRightSubjects", GrpcWinForms.Controls.UserPermissionsUI.Models.RightsScope.Local) { MdiParent = this };
            f.ShowWithPermission("LocalRightSubjects");
        }

        private void LocalRolesToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is RolesManagerForm { Scope.IsGlobal: false }) { child.Activate(); return; }
            }
            var f = new RolesManagerForm("LocalRightRoles", GrpcWinForms.Controls.UserPermissionsUI.Models.RightsScope.Local) { MdiParent = this };
            f.ShowWithPermission("LocalRightRoles");
        }

        private void ObjectsRightsToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is RightObjectsManagerForm { Scope.IsGlobal: true }) { child.Activate(); return; }
            }
            var f = new RightObjectsManagerForm(GlobalRights.RightObjects, GrpcWinForms.Controls.UserPermissionsUI.Models.RightsScope.Global) { MdiParent = this };
            f.ShowWithPermission(GlobalRights.RightObjects);
        }

        private void SubjectsRightsToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is SubjectsManagerForm { Scope.IsGlobal: true }) { child.Activate(); return; }
            }
            var f = new SubjectsManagerForm(GlobalRights.RightSubjects, GrpcWinForms.Controls.UserPermissionsUI.Models.RightsScope.Global) { MdiParent = this };
            f.ShowWithPermission(GlobalRights.RightSubjects);
        }

        private void RolesRightsToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is RolesManagerForm { Scope.IsGlobal: true }) { child.Activate(); return; }
            }
            var f = new RolesManagerForm(GlobalRights.Roles, GrpcWinForms.Controls.UserPermissionsUI.Models.RightsScope.Global) { MdiParent = this };
            f.ShowWithPermission(GlobalRights.Roles);
        }

        /// <summary>
        /// Пункты меню «Складские операции»: в Tag пункта — код типа документа (ветки типов).
        /// Форма списка с этим кодом открывается один раз, повторный выбор её активирует.
        /// </summary>
        private void WhDocumentsMenuItem_Click(object sender, EventArgs e)
        {
            if (sender is not ToolStripMenuItem item || item.Tag is not string code) return;

            foreach (Form child in MdiChildren)
            {
                if (child is WhDocumentsForm form && form.Type?.Code == code)
                {
                    child.Activate();
                    return;
                }
            }
            var f = new WhDocumentsForm()
            {
                Type = new DocumentType() { Code = code },
                Text = item.Text,
                MdiParent = this
            };
            f.ShowWithPermission(GrpcWinForms.Controls.PermissionManager.Rights.CodeOf(code));
        }

        private void WhStockToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is WhStockForm) { child.Activate(); return; }
            }
            var f = new WhStockForm { MdiParent = this };
            f.ShowWithPermission("WhStock");
        }

        private void TestFormToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is InventoryActForm_New) { child.Activate(); return; }
            }
            var f = new InventoryActForm_New() { MdiParent = this };
            f.Show();
        }
    }
}
