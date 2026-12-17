using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Data;
using System.Drawing;
using System.Linq;
using System.Text;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace GrpcWinForms.Objects.Statuses.Views
{
    public partial class SetStatusForm : Form
    {
        // Форма отображает ВСЕ статусы, которые есть для данного типа документа
        // Каждый статус отображается в виде StatusControl.
        // Если данный статус не доступен, то StatusControl.Enabled = false.
        // Сохранение статусов происходит по кнопке "Ok", при этом все статусы, которые были изменены, сохраняются в базу данных.
        // Если пользователь нажимает "Cancel", то все изменения отменяются.

        public SetStatusForm()
        {
            InitializeComponent();
        }
    }
}
