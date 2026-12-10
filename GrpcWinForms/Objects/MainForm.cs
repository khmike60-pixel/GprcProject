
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
using GrpcWinForms.Objects.Geolocations.Views;
using GrpcWinForms.Objects.Locations.Views;
using GrpcWinForms.Objects.OurCompanies.Forms;
using GrpcWinForms.Objects.Products.ProductsForm;
using GrpcWinForms.Objects.SalePurchaseTypes.Forms;
using GrpcWinForms.Objects.WhDocuments.Views;
using GrpcWinForms.Objects.Stocks.Views;
using GrpcWinForms.Objects.Test;
using GrpcWinForms.Objects.Units.Forms;
using GrpcWinForms.Objects.Users;
using GrpcWinForms.Objects.Users.Forms;
using System;
using System.Threading.Tasks;
using System.Windows.Forms;
using System.Xml.Linq;
using GrpcCommonNet.Library.Common;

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
            GlobalConfig.LocalDataBase = "cwatis";
            GlobalConfig.GlobalDataBase = "global_db";
            GlobalConfig.SubjectId = MainClass.User.Id;
        }

        private async void MainForm_Load(object sender, EventArgs e)
        {
            try
            {
                GrpcWinForms.Controls.PermissionManager.GlobalConfig.Enabled = true;
                GrpcWinForms.Controls.PermissionManager.GlobalConfig.LocalDataBase = "cwatis";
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
            f.Show();
        }

        private void UnitsToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is UnitsForm) { child.Activate(); return; }
            }
            var f = new UnitsForm { MdiParent = this };
            f.Show();

        }

        private void ApplicationsToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is ApplicationsForm) { child.Activate(); return; }
            }
            var f = new ApplicationsForm { MdiParent = this };
            f.Show();

        }

        private void ContragentsToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is ContragentsForm) { child.Activate(); return; }
            }
            var f = new ContragentsForm { MdiParent = this };
            f.Show();

        }

        private void географияToolStripMenuItem_Click(object sender, EventArgs e)
        {

        }

        private void GeolocationsToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is GeolocationForm) { child.Activate(); return; }
            }
            var f = new GeolocationForm { MdiParent = this };
            f.Show();
        }

        private void RatesToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is RatesForm) { child.Activate(); return; }
            }
            var f = new RatesForm { MdiParent = this };
            f.Show();
        }

        private void ProductsToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is ProductsForm) { child.Activate(); return; }
            }
            var f = new ProductsForm { MdiParent = this };
            f.Show();
        }

        private void UsersOfAppToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is UsersAppForm) { child.Activate(); return; }
            }
            var f = new UsersAppForm { MdiParent = this };
            f.Show();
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
            f.Show();
        }

        private void ContractTypesToolStripMenuItem_Click(object sender, EventArgs e)
        {
            string headCode = "Contracts";
            foreach (Form child in MdiChildren)
            {
                if (child is DocumentTypesForm && ((DocumentTypesForm)child).HeadCode == headCode) { child.Activate(); return; }
            }
            var f = new DocumentTypesForm { MdiParent = this, HeadCode = "Contracts" };
            f.Show();

        }

        private void DepartmentsToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is DepartamentsForm) { child.Activate(); return; }
            }
            var f = new DepartamentsForm { MdiParent = this };
            f.Show();
        }

        private void OurCompanyToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is OurCompaniesForm) { child.Activate(); return; }
            }
            var f = new OurCompaniesForm { MdiParent = this };
            f.Show();

        }

        private void BanksToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is BanksForm) { child.Activate(); return; }
            }
            var f = new BanksForm { MdiParent = this };
            f.Show();

        }

        private void EmployeeToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is EmployeesForm) { child.Activate(); return; }
            }
            var f = new EmployeesForm { MdiParent = this };
            f.Show();
        }

        private void UsersToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is UsersForm) { child.Activate(); return; }
            }
            var f = new UsersForm { MdiParent = this };
            f.Show();
        }

        private void ContragentsShortToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is ContragentsShortForm) { child.Activate(); return; }
            }
            var f = new ContragentsShortForm { MdiParent = this };
            f.Show();

        }

        private void SalePurchaseTypesToolStripMenuItem_Click_2(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is SalePurchaseTypesForm) { child.Activate(); return; }
            }
            var f = new SalePurchaseTypesForm { MdiParent = this };
            f.Show();

        }

        private void SalePurchaseRatesToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is SalePurchaseRatesForm) { child.Activate(); return; }
            }
            var f = new SalePurchaseRatesForm { MdiParent = this };
            f.Show();
        }

        private void AllContrtactsToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is ContractsForm) { child.Activate(); return; }
            }
            var f = new ContractsForm { MdiParent = this };
            f.Show();

        }

        private void WhDocumentTypesToolStripMenuItem_Click(object sender, EventArgs e)
        {
            string headCode = "WhDocuments";
            foreach (Form child in MdiChildren)
            {
                if (child is DocumentTypesForm && ((DocumentTypesForm)child).HeadCode == headCode ) { child.Activate(); return; }
            }
            var f = new DocumentTypesForm { MdiParent = this, HeadCode = "WhDocuments" };
            f.Show();

        }

        private void ContractTempatesToolStripMenuItem_Click(object sender, EventArgs e)
        {

        }

        private void AllDocumrntsToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is WhDocumentsForm) { child.Activate(); return; }
            }
            var f = new WhDocumentsForm { MdiParent = this };
            f.Show();
        }

        private void StocksToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is StocksForm) { child.Activate(); return; }
            }
            var f = new StocksForm { MdiParent = this };
            f.Show();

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
            f.Show();

        }

        private void LocalObjectsToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is RightObjectsManagerForm) { child.Activate(); return; }
            }
            var f = new RightObjectsManagerForm("LocalRightObjects") { MdiParent = this };
            f.ShowWithPermission();

        }


        private void LocalRolesToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (Form child in MdiChildren)
            {
                if (child is RolesManagerForm) { child.Activate(); return; }
            }
            var f = new RolesManagerForm("LocalRightRoles") { MdiParent = this };
            f.ShowWithPermission();
        }

        private void RequestShipmentToolStripMenuItem_Click(object sender, EventArgs e)
        {
            DocumentType documentType = new() { Code = "Request_Shipment" };
            foreach (Form child in MdiChildren)
            {
                if (child is WhDocumentsForm && ((WhDocumentsForm)child).Type.Code == documentType.Code)
                {
                    child.Activate();
                    return;
                }
            }
            var f = new WhDocumentsForm()
            {
                Type = new DocumentType() { Code = documentType.Code },
                Text = ((ToolStripMenuItem)sender).Text,
                MdiParent = this
            };
            f.ShowWithPermission();
        }

        private void RequestReceiptToolStripMenuItem_Click(object sender, EventArgs e)
        {
            DocumentType documentType = new() { Code = "Request_ExpectedReceipt" };
            foreach (Form child in MdiChildren)
            {
                if (child is WhDocumentsForm && ((WhDocumentsForm)child).Type.Code == documentType.Code)
                {
                    child.Activate();
                    return;
                }
            }
            var f = new WhDocumentsForm()
            {
                Type = new DocumentType() { Code = documentType.Code },
                Text = ((ToolStripMenuItem)sender).Text,
                MdiParent = this
            };
            f.ShowWithPermission();
        }

        private void RequestAllToolStripMenuItem_Click(object sender, EventArgs e)
        {
            DocumentType documentType = new() { Code = "WhDocuments" };   // узла «Заявки» больше нет: все складские документы
            foreach (Form child in MdiChildren)
            {
                if (child is WhDocumentsForm && ((WhDocumentsForm)child).Type.Code == documentType.Code)
                {
                    child.Activate();
                    return;
                }
            }
            var f = new WhDocumentsForm()
            {
                Type = new DocumentType() { Code = documentType.Code },
                Text = ((ToolStripMenuItem)sender).Text,
                MdiParent = this
            };
            f.ShowWithPermission();
        }

        private void OutDocumentsToolStripMenuItem_Click(object sender, EventArgs e)
        {
            DocumentType documentType = new() { Code = "Order_Output" };
            foreach (Form child in MdiChildren)
            {
                if (child is WhDocumentsForm && ((WhDocumentsForm)child).Type.Code == documentType.Code)
                {
                    child.Activate();
                    return;
                }
            }
            var f = new WhDocumentsForm()
            {
                Type = new DocumentType() { Code = documentType.Code },
                Text = ((ToolStripMenuItem)sender).Text,
                MdiParent = this
            };
            f.ShowWithPermission();
        }

        private void InpDocumentsToolStripMenuItem_Click(object sender, EventArgs e)
        {
            DocumentType documentType = new() { Code = "Order_Input" };
            foreach (Form child in MdiChildren)
            {
                if (child is WhDocumentsForm && ((WhDocumentsForm)child).Type.Code == documentType.Code)
                {
                    child.Activate();
                    return;
                }
            }
            var f = new WhDocumentsForm()
            {
                Type = new DocumentType() { Code = documentType.Code },
                Text = ((ToolStripMenuItem)sender).Text,
                MdiParent = this
            };
            f.ShowWithPermission();
        }

        private void InventoryToolStripMenuItem_Click(object sender, EventArgs e)
        {
            DocumentType documentType = new() { Code = "Inventory_Act" };
            foreach (Form child in MdiChildren)
            {
                if (child is WhDocumentsForm && ((WhDocumentsForm)child).Type.Code == documentType.Code)
                {
                    child.Activate();
                    return;
                }
            }
            var f = new WhDocumentsForm()
            {
                Type = new DocumentType() { Code = documentType.Code },
                Text = ((ToolStripMenuItem)sender).Text,
                MdiParent = this
            };
            f.ShowWithPermission();
        }
    }
}
