using Google.Protobuf.WellKnownTypes;
using GrpcCommonNet.Library.Contract;
using GrpcCommonNet.Library.Contragent;
using GrpcCommonNet.Library.Employee;
using GrpcCommonNet.Library.User;
using GrpcWinForms.GrpcUtils;
using GrpcWinForms.Objects.Contragents.Forms;
using GrpcWinForms.Objects.Users.Forms;
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Data;
using System.Drawing;
using System.Linq;
using System.Security.Cryptography.Xml;
using System.Text;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace GrpcWinForms.Objects.Contracts.Forms.Controls
{
    public partial class ManagerControl : UserControl
    {
        private Contract _contract = new Contract();
        public Contract Contract { get => _contract; set => _contract = value; }

        private string[] projectTypes = new string[] { "стандартный", "проект", "распродажа" };

        private bool readOnly = false;
        public bool ReadOnly
        {
            get => readOnly;
            set
            {
                readOnly = value;
                smartBoxInitiator.ReadOnly = readOnly;
                smartBoxExecutor.ReadOnly = readOnly;
                smartBoxCreator.ReadOnly = readOnly;
                cbProjectType.ReadOnly = readOnly;
                tbComment.ReadOnly = readOnly;
            }
        }

        public ManagerControl()
        {
            InitializeComponent();
        }
        public ManagerControl(Contract contract)
        {
            InitializeComponent();
            _contract = contract;
        }

        public void SetControl(Contract cntr)
        {
            _contract = cntr;
            if (_contract.Id == 0) // Новый контракт
            {

            }
            // Инициатор, Исполнитель, Создатель
            // список может быть ещё не загружен — SetSelected показывает текст, Id найдётся после загрузки
            smartBoxInitiator.SetSelected(_contract.Initiator?.Id ?? 0, _contract.Initiator?.Name);
            smartBoxExecutor.SetSelected(_contract.Executor?.Id ?? 0, _contract.Executor?.Name);
            if (_contract.Audit == null) _contract.Audit = new GrpcCommonNet.Library.Common.AuditInfo();
            smartBoxCreator.SetSelected(_contract.Audit.CreateUserid, _contract.Audit.CreateBy);

            // Менеджерский тип
            cbProjectType.Items.Clear();
            cbProjectType.Items.AddRange(projectTypes);
            switch (_contract.ProjectType)
            {
                case ProjectTypes.Standart: cbProjectType.SelectedIndex = 0; break;
                case ProjectTypes.Project: cbProjectType.SelectedIndex = 1; break;
                case ProjectTypes.Sale: cbProjectType.SelectedIndex = 2; break;
                default: cbProjectType.SelectedIndex = 0; break;
            }

            // Описание
            tbComment.Text = Contract.Comment;

        }

        private void tbComment_TextChanged(object sender, EventArgs e)
        {
            _contract.Comment = tbComment.Text;
            switch (cbProjectType.SelectedIndex)
            {
                case 0: _contract.ProjectType = ProjectTypes.Standart; break;
                case 1: _contract.ProjectType = ProjectTypes.Project; break;
                case 2: _contract.ProjectType = ProjectTypes.Sale; break;
            }
        }

        private async void ManagerControl_Load(object sender, EventArgs e)
        {
            if (DesignMode) return;
            try
            {
                ContragentFilterRequest request = new ContragentFilterRequest()
                { PrefixNotEmpty = true, TypeFilter = GrpcCommonNet.Library.Common.ContragentTypeFilter.PersonFilter};
                ListContragentResponse response = await GrpcRetry.CallAsync(() =>
                    GrpcClients.GrpcClients.Contragent.ShortListContragentAsync(request).ResponseAsync
                );

                // Инициатор и исполнитель — сотрудники с префиксом; в поле — префикс
                var persons = response.Contragents.ToList();
                foreach (var box in new[] { smartBoxInitiator, smartBoxExecutor })
                {
                    box.ValueMember = "Id";
                    box.DisplayMember = "Prefix";
                    box.Columns.Clear();
                    box.AddFixedColumn()
                       .AddColumn("Prefix", "Префикс", 70)
                       .AddColumn("Name", "ФИО", footer: true);
                    box.MinDropDownWidth = 300;
                    box.ModalFormFactory = () => new ContragentsShortForm()
                    {
                        DialogMode = true,
                        TypeFilter = GrpcCommonNet.Library.Common.ContragentTypeFilter.PersonFilter,
                        ContragentTypeEnable = false,
                        CheckedPrefixEnable = false,
                        CheckedPrefix = true
                    };
                    box.ItemsSource = persons;
                }

                UserFilterRequest request1 = new UserFilterRequest()
                {
                    FieldMask = new FieldMask() { Paths = { "id", "contragent.name" } }
                };
                ListUserResponse response1 = await GrpcRetry.CallAsync(() =>
                    GrpcClients.GrpcClients.User.GetListUserAsync(request1).ResponseAsync
                );

                smartBoxCreator.ValueMember = "Id";
                smartBoxCreator.DisplayMember = "Contragent.Name";
                smartBoxCreator.Columns.Clear();
                smartBoxCreator.AddFixedColumn()
                               .AddColumn("Contragent.Name", "Пользователь", footer: true);
                smartBoxCreator.MinDropDownWidth = 250;
                smartBoxCreator.ModalFormFactory = () => new UsersForm() { DialogMode = true };
                smartBoxCreator.ItemsSource = response1.Users.ToList();

            }
            catch (Exception ex)
            {
                MessageBox.Show(string.Join(Environment.NewLine,
                    "Ошибка при загрузки данных",
                    ex.Message));
            }
        }
    }
}
