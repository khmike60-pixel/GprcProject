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
    public partial class StatusControl : UserControl
    {
        // lNameStatus - принимает наименование статуса.
        // chkSelected - установлен ли данный статус или нет.
        //      При этом, если статус установлен, то chkSelected.Text = аббревиатура установившего,иначе пусто.
        // dtSelected - редактируемая дата, когда статус вступил в действие <= Now.
        //      По умолчанию = Now.
        // dtMetaData - нередактируемая дата, когда статус был установлен в базе данных. Всегда Now

        public StatusControl()
        {
            InitializeComponent();
        }
    }
}
