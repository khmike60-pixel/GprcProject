using GrpcWinForms.Controls.PermissionManager;
using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.Contragent;
using GrpcWinForms.GrpcUtils;
using GrpcWinForms.Models;
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Data;
using System.Drawing;
using System.Linq;
using System.Text;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace GrpcWinForms.Objects.OurCompanies.Forms
{
    public partial class OurCompaniesForm : Form
    {
        private static ContragentServices.ContragentServicesClient _service;
        private Loader loaderContragent = new Loader();
        int row = 0;

        protected override string? RightCode => GlobalRights.OurCompanies;

        protected override void ApplyRights(bool canEdit)
        {
            toolStripButtonNew.Enabled = canEdit;
            toolStripButtonDouble.Enabled = canEdit;
            toolStripButtonDelete.Enabled = canEdit;
            toolStripButtonEdit.Enabled = canEdit;
        }

        public OurCompaniesForm()
        {
            InitializeComponent();

            entityControlMain.ReadOnly = personControlMain.ReadOnly = true;
            loaderContragent.Parent = smartGrid1;
            loaderContragent.Size = smartGrid1.Size;

            c1SplitterPanel2.Collapsed = true;
        }

        private void OurCompanies_Load(object sender, EventArgs e)
        {

            comboBoxType.SelectedIndex = 0;
            Refresh(sender, e);
        }

        private async Task<bool> Refresh(object sender, EventArgs e)
        {
            loaderContragent.ShowLoader();
            try
            {
                var type = comboBoxType.SelectedIndex == 0 ? ContragentTypeFilter.All :
                           comboBoxType.SelectedIndex == 1 ? ContragentTypeFilter.EntityFilter :
                           comboBoxType.SelectedIndex == 2 ? ContragentTypeFilter.PersonFilter : ContragentTypeFilter.UnknownFilter;

                ContragentFilterRequest request = new ContragentFilterRequest()
                {
                    TypeFilter = type,
                    Taxno = string.IsNullOrWhiteSpace(textBoxTaxno.Text) ? String.Empty : textBoxTaxno.Text,
                    Name = string.IsNullOrWhiteSpace(textBoxName.Text) ? String.Empty : textBoxName.Text,
                    //CountrySymbol = comboBoxCountry.SelectedValue.ToString() ?? String.Empty
                };
                request.FieldMask = new Google.Protobuf.WellKnownTypes.FieldMask()
                {
                    Paths = { "id", "name", "taxno", "type", "country_symbol" }
                };

                ListContragentResponse response = await GrpcRetry.CallAsync(() => 
                    GrpcClients.GrpcClients.Contragent.GetListOurCompanyAsync(request).ResponseAsync);


                BindingList<Contragent> contragents = new BindingList<Contragent>(response.Contragents);
                smartGrid1.BindList(contragents);
                loaderContragent.HideLoader();
                return true;
            }
            catch (Exception ex)
            {
                MessageBox.Show(ex.Message, "Ошибка", MessageBoxButtons.OK, MessageBoxIcon.Error);
                return false;
                // test

            }
        }

        private void smartGrid_GetUnboundValue(object sender, C1.Win.FlexGrid.UnboundValueEventArgs e)
        {
            Contragent contragent = smartGrid1.ItemAt<Contragent>(e.Row);
            if (e.Row < smartGrid1.Rows.Fixed || e.Row >= smartGrid1.Rows.Count || contragent == null)
                return;
            switch (smartGrid1.Cols[e.Col].Name)
            {
                case "colType":
                    {
                        switch (contragent.Type)
                        {
                            case ContragentType.Entity:
                                e.Value = "ЮЛ";
                                break;
                            case ContragentType.Person:
                                e.Value = "ФЛ";
                                break;
                            default:
                                e.Value = "Неизв.";
                                break;
                        }
                        break;
                    }
            }
        }

        private async void smartGrid_AfterSelChange(object sender, C1.Win.FlexGrid.RangeEventArgs e)
        {
            
            if (smartGrid1.RowSel <= smartGrid1.Rows.Fixed - 1) return;
            if (row == smartGrid1.Row) return;
            else row = smartGrid1.Row;

                Contragent contragent = smartGrid1.ItemAt<Contragent>(smartGrid1.RowSel);
            if (contragent == null) return;

            contragent = await GetContragent(contragent.Id);
            try
            {
                if (contragent.Type == ContragentType.Entity)
                {
                    entityControlMain.ShowContragent(contragent);
                    c1DockingTabPageEntity.TabVisible = true;
                    c1DockingTabPagePerson.TabVisible = false;
                    c1DockingTabPageUnknow.TabVisible = false;
                }
                else if (contragent.Type == ContragentType.Person)
                {
                    personControlMain.ShowContragent(contragent);
                    c1DockingTabPageEntity.TabVisible = false;
                    c1DockingTabPagePerson.TabVisible = true;
                    c1DockingTabPageUnknow.TabVisible = false;
                }
                else
                {
                    UnknowComtrolFill(contragent);
                    c1DockingTabPageEntity.TabVisible = false;
                    c1DockingTabPagePerson.TabVisible = false;
                    c1DockingTabPageUnknow.TabVisible = true;
                }
            }
            catch (Exception ex)
            {
                MessageBox.Show(ex.Message, "Ошибка", MessageBoxButtons.OK, MessageBoxIcon.Error);

            }
            return;
        }

        private async Task<Contragent> GetContragent(int id)
        {

            ContragentRequest request = new ContragentRequest()
            {
                Id = id
                //FieldMask = new FieldMask() { Paths = { "id", "name", "taxno", "type", "country_symbol", "enity" } }
            };
            ContragentResponse response = await GrpcRetry.CallAsync(() => 
                GrpcClients.GrpcClients.Contragent.GetContragentAsync(request).ResponseAsync);

            return response.Contragent;
        }

        private void UnknowComtrolFill(Contragent contragent)
        {
            unknowControl.textBoxName.Text = contragent.Name;
            unknowControl.textBoxId.Text = contragent.Id.ToString();
        }
    }
}
