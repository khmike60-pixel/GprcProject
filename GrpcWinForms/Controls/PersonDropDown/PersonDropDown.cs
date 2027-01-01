using GrpcCommonNet.Library.Common;
using GrpcWinForms.Objects.Contragents.Forms;
using GrpcWinForms.Objects.Contragents.Repositories;
using SmartLib.Base.SmartBox;
using System.ComponentModel;

namespace GrpcWinForms.Controls.PersonDropDown
{
    /// <summary>
    /// Выбор физлица из контрагентов («Через кого»). Список загружается при первом открытии и фильтруется
    /// по вводу; «×» очищает, «…» — создать новое физлицо.
    /// </summary>
    public partial class PersonDropDown : SmartBox
    {
        public PersonDropDown()
        {
            InitializeComponent();
            Setup();
        }

        public PersonDropDown(IContainer container) : base(container)
        {
            InitializeComponent();
            Setup();
        }

        private void Setup()
        {
            if (LicenseManager.UsageMode == LicenseUsageMode.Designtime) return;

            ValueMember = nameof(Contragent.Id);
            DisplayMember = nameof(Contragent.Name);
            AddFixedColumn();
            AddColumn(nameof(Contragent.Name), "Ф.И.О.", footer: true);
            AddColumn(nameof(Contragent.Taxno), "ПИНФЛ", 110);
            MinDropDownWidth = 350;
            ItemsLoader = async () => await ContragentsRepository.ListPersonsAsync();
            ModalFormFactory = () => ContragentForm.ForNew(ContragentType.Person);
            ModalSelectedProperty = nameof(ContragentForm.SavedContragent);
        }

        /// <summary>Выбранное физлицо (Id и краткое имя); null — не выбрано.</summary>
        [Browsable(false), DesignerSerializationVisibility(DesignerSerializationVisibility.Hidden)]
        public Contragent? SelectedPerson
        {
            get => SelectedId > 0 ? GetSelected<Contragent>() ?? new Contragent { Id = SelectedId, Name = Text, Type = ContragentType.Person } : null;
            set => SetSelected(value?.Id ?? 0, value?.Name);
        }
    }
}
