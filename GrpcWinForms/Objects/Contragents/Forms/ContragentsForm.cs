using GrpcWinForms.Controls.PermissionManager;
using Google.Protobuf.WellKnownTypes;
using GrpcCommonNet.Library.Common;
using GrpcCommonNet.Library.Contragent;
using GrpcWinForms.GrpcUtils;
using GrpcWinForms.Models;
using GrpcWinForms.Objects.Contragents.Repositories;
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Data;
using System.Drawing;
using System.Linq;
using System.Text;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace GrpcWinForms.Objects.Contragents.Forms
{
    public partial class ContragentsForm : Form
    {
        private static ContragentServices.ContragentServicesClient _service;
        private BindingList<Contragent> contragents = new BindingList<Contragent>();
        private int shownId;                 // чьи данные показаны справа
        private int detailsRequest;          // устаревшие ответы отбрасываются

        public bool ModeEdit { get; set; } = false;
        public Contragent SelectedContragent { get; set; } = null;

        protected override string? RightCode => GlobalRights.Contragents;

        /// <summary>«Редактировать» остаётся: без права карточка открывается для просмотра.</summary>
        protected override void ApplyRights(bool canEdit)
        {
            toolStripButtonNew.Enabled = canEdit;
            toolStripButtonDouble.Enabled = canEdit;
            toolStripButtonDelete.Enabled = canEdit;
        }

        public ContragentsForm()
        {
            InitializeComponent();

            c1SplitterPanel2.Collapsed = true;
            entityControlMain.ReadOnly = personControlMain.ReadOnly = unknowControl.ReadOnly = true;

            var newMenu = new ContextMenuStrip();
            newMenu.Items.Add("Юридическое лицо", null, (s, e) => Create(ContragentForm.ForNew(ContragentType.Entity)));
            newMenu.Items.Add("Физическое лицо", null, (s, e) => Create(ContragentForm.ForNew(ContragentType.Person)));
            toolStripButtonNew.Click += (s, e) => newMenu.Show(toolStrip1, toolStripButtonNew.Bounds.Left, toolStripButtonNew.Bounds.Bottom);
            Disposed += (s, e) => newMenu.Dispose();
            toolStripButtonDouble.Click += async (s, e) => await CopyAsync();
            toolStripButtonEdit.Click += (s, e) => EditCurrent();
            toolStripButtonDelete.Click += async (s, e) => await DeleteAsync();
        }

        private void ContragentsForm_Load(object sender, EventArgs e)
        {
            comboBoxType.SelectedIndex = 0;
            Refresh(sender, e);
        }

        private async Task<bool> Refresh(object sender, EventArgs e)
        {

            Utils.SetBusy(true, sender);
            toolStrip1.Enabled = panel1.Enabled = false;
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
                };
                request.FieldMask = new Google.Protobuf.WellKnownTypes.FieldMask()
                {
                    Paths = { "id", "name", "taxno", "type", "country_symbol" }
                };
                CountListContragentResponse responseCount = await GrpcRetry.CallAsync(() =>
                    GrpcClients.GrpcClients.Contragent.CountListContragentAsync(request).ResponseAsync
                );

                ListContragentResponse response = await GrpcRetry.CallAsync(() =>
                    GrpcClients.GrpcClients.Contragent.ShortListContragentAsync(request).ResponseAsync
                );


                contragents = new BindingList<Contragent>(response.Contragents);
                smartGrid1.BindList(contragents);

                toolStrip1.Enabled = panel1.Enabled = true;
                Utils.SetBusy(false, sender);

                return true;
            }
            catch (Exception ex)
            {
                toolStrip1.Enabled = panel1.Enabled = true;
                Utils.SetBusy(false, sender);
                MessageBox.Show(ex.Message, "Ошибка", MessageBoxButtons.OK, MessageBoxIcon.Error);

                return false;
                // test

            }
        }

        private void toolStripButtonRefresh_Click(object sender, EventArgs e)
        {
            Refresh(sender, e);
        }

        private async void smartGrid_AfterSelChange(object sender, C1.Win.FlexGrid.RangeEventArgs e)
        {
            Contragent contragent = smartGrid1.ItemAt<Contragent>(smartGrid1.RowSel);
            if (contragent == null || contragent.Id == shownId) return;

            shownId = contragent.Id;
            int request = ++detailsRequest;
            IDisposable busy = Utils.Busy(this);
            try
            {
                Contragent full = await ContragentsRepository.GetAsync(contragent.Id);
                if (request == detailsRequest && !IsDisposed) ShowDetails(full);
            }
            catch (Exception ex)
            {
                busy.Dispose();
                if (request != detailsRequest || IsDisposed) return;
                shownId = 0;
                MessageBox.Show(ex.Message, "Ошибка", MessageBoxButtons.OK, MessageBoxIcon.Error);
            }
            finally
            {
                busy.Dispose();
            }
        }

        /// <summary>Данные контрагента справа от списка.</summary>
        private void ShowDetails(Contragent contragent)
        {
            shownId = contragent.Id;
            if (contragent.Type == ContragentType.Entity) entityControlMain.ShowContragent(contragent);
            else if (contragent.Type == ContragentType.Person) personControlMain.ShowContragent(contragent);
            else unknowControl.ShowContragent(contragent);
            c1DockingTabPageEntity.TabVisible = contragent.Type == ContragentType.Entity;
            c1DockingTabPagePerson.TabVisible = contragent.Type == ContragentType.Person;
            c1DockingTabPageUnknow.TabVisible = contragent.Type == ContragentType.Unknown;
        }

        #region Создание, изменение, удаление

        /// <summary>Открывает форму нового контрагента; созданный встаёт перед текущей строкой.</summary>
        private void Create(ContragentForm form)
        {
            using (form)
            {
                if (form.ShowDialog(this) != DialogResult.OK || form.SavedContragent == null) return;
                detailsRequest++;
                ShowDetails(form.SavedContragent);
                smartGrid1.InsertBeforeCurrent(contragents, form.SavedContragent);
            }
        }

        private async Task CopyAsync()
        {
            Contragent current = CurrentForCopy();
            if (current == null) return;

            Contragent full;
            IDisposable busy = Utils.Busy(this);
            try
            {
                full = await ContragentsRepository.GetAsync(current.Id);
            }
            catch (Exception ex)
            {
                busy.Dispose();
                MessageBox.Show(this, ex.Message, "Дублировать", MessageBoxButtons.OK, MessageBoxIcon.Error);
                return;
            }
            finally
            {
                busy.Dispose();
            }
            if (!IsDisposed) Create(ContragentForm.ForCopy(full));
        }

        private void EditCurrent()
        {
            Contragent current = smartGrid1.ItemAt<Contragent>(smartGrid1.Row);
            if (current == null) return;

            using ContragentForm form = ContragentForm.ForEdit(current);
            form.ViewOnly = !CanEdit;
            if (form.ShowDialog(this) != DialogResult.OK || form.SavedContragent == null) return;
            smartGrid1.ReplaceItem(contragents, current, form.SavedContragent);
            detailsRequest++;
            ShowDetails(form.SavedContragent);
        }

        /// <summary>Текущий контрагент — юрлицо или физлицо; иначе сообщение и null.</summary>
        private Contragent CurrentForCopy()
        {
            Contragent current = smartGrid1.ItemAt<Contragent>(smartGrid1.Row);
            if (current == null) return null;
            if (current.Type != ContragentType.Unknown) return current;
            MessageBox.Show(this, "Дублировать можно только юрлица и физлица.", "Дублировать", MessageBoxButtons.OK, MessageBoxIcon.Information);
            return null;
        }

        /// <summary>Удаляет помеченных, без пометок — текущего. Используемые остаются: показывается, где они используются.</summary>
        private async Task DeleteAsync()
        {
            List<Contragent> items = smartGrid1.MarkedItems<Contragent>();
            if (items.Count == 0 && smartGrid1.ItemAt<Contragent>(smartGrid1.Row) is { } current) items.Add(current);
            if (items.Count == 0) return;

            string question = items.Count == 1 ? $"Удалить контрагента «{items[0].Name}»?" : $"Удалить помеченных контрагентов: {items.Count}?";
            if (MessageBox.Show(this, question, "Удаление", MessageBoxButtons.YesNo, MessageBoxIcon.Question, MessageBoxDefaultButton.Button2) != DialogResult.Yes)
                return;

            List<UndeletedItem> undeleted;
            toolStrip1.Enabled = false;
            IDisposable busy = Utils.Busy(this);
            try
            {
                undeleted = await ContragentsRepository.DeleteAsync(items.Select(c => c.Id));
            }
            catch (Exception ex)
            {
                busy.Dispose();
                MessageBox.Show(this, ex.Message, "Удаление", MessageBoxButtons.OK, MessageBoxIcon.Error);
                return;
            }
            finally
            {
                busy.Dispose();
                toolStrip1.Enabled = true;
            }
            if (IsDisposed) return;

            Dictionary<int, string> reasons = undeleted.ToDictionary(u => u.Id, u => u.Reason);
            smartGrid1.RemoveItems(contragents, items.Where(c => !reasons.ContainsKey(c.Id)).ToList());
            if (reasons.Count == 0) return;

            const int shown = 10;
            IEnumerable<string> lines = items.Where(c => reasons.ContainsKey(c.Id)).Take(shown).Select(c => $"«{c.Name}»: {reasons[c.Id]}");
            MessageBox.Show(this, "Не удалены:" + Environment.NewLine + string.Join(Environment.NewLine, lines)
                + (reasons.Count > shown ? $"{Environment.NewLine}и ещё {reasons.Count - shown}" : string.Empty),
                "Удаление", MessageBoxButtons.OK, MessageBoxIcon.Information);
        }

        #endregion

        private void smartGrid_AfterResizeColumn(object sender, C1.Win.FlexGrid.RowColEventArgs e)
        {
            smartGrid1.Cols["Name"].StarWidth = "*";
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

        private void smartGrid_DoubleClick(object sender, EventArgs e)
        {
            if (smartGrid1.ItemAt<object>(smartGrid1.MouseRow) == null) return;       // заголовок, итоги или пустое место
            if (!ModeEdit)
            {
                EditCurrent();
                return;
            }
            SelectedContragent = smartGrid1.ItemAt<Contragent>(smartGrid1.Row);
            this.DialogResult = DialogResult.OK;
            this.Close();
        }
    }
}
