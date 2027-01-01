using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Data;
using System.Drawing;
using System.Linq;
using System.Text;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace GrpcWinForms.Controls.FormTemplate
{
    public partial class Form : System.Windows.Forms.Form
    {
        public Form()
        {
            InitializeComponent();
        }

        #region Права в форме

        private bool rightsRead;        // права прочитаны при открытии из меню

        /// <summary>
        /// Объект прав, по которому форма закрывает правку. null — форма правами не управляет.
        /// Права читаются и когда форма открыта для выбора (из документа, контракта).
        /// </summary>
        protected virtual string? RightCode => null;

        /// <summary>Есть право на редактирование. Пока права не прочитаны — false.</summary>
        [Browsable(false)]
        public bool CanEdit { get; private set; } = true;

        /// <summary>Есть право «Проверяет» (кнопка «Проверить»). От права на редактирование не зависит.</summary>
        [Browsable(false)]
        public bool CanCheck { get; private set; } = true;

        /// <summary>Есть право «Утверждает» (кнопка «Утвердить»). От права на редактирование не зависит.</summary>
        [Browsable(false)]
        public bool CanApprove { get; private set; } = true;

        /// <summary>Закрывает или открывает кнопки правки. Вызывается до показа формы и после чтения прав.</summary>
        protected virtual void ApplyRights(bool canEdit) { }

        /// <summary>
        /// Карточка только для просмотра: поля не меняются, вместо «ОК» и «Отмена» — «Закрыть».
        /// Задаётся до показа.
        /// </summary>
        [Browsable(false)]
        [DesignerSerializationVisibility(DesignerSerializationVisibility.Hidden)]
        public bool ViewOnly { get; set; }

        protected override void OnLoad(EventArgs e)
        {
            bool readRights = RightCode != null && !rightsRead;
            if (readRights) ChangeRight(PermissionManager.ObjectRight.None);

            base.OnLoad(e);

            if (ViewOnly) ViewOnlyMode.Apply(this);
            if (readRights) _ = ReadRightsAsync(RightCode!);
        }

        private async Task ReadRightsAsync(string code)
        {
            PermissionManager.ObjectRight right = await PermissionManager.Rights.ReadForFormAsync(this, code);
            if (!IsDisposed) ChangeRight(right);
        }

        private void ChangeRight(PermissionManager.ObjectRight right)
        {
            CanEdit = right.CanEdit;
            CanCheck = right.CanCheck;
            CanApprove = right.CanApprove;
            ApplyRights(right.CanEdit);
        }

        #endregion

        /// <summary>
        /// Показывает форму, если у пользователя есть просмотр объекта прав code; иначе сообщает и закрывает её.
        /// Права читаются с сервера при каждом открытии.
        /// </summary>
        public async void ShowWithPermission(string code)
        {
            string? error = null;
            using (GrpcWinForms.Models.Utils.Busy(MdiParent ?? this))
            {
                try
                {
                    PermissionManager.ObjectRight right = await PermissionManager.Rights.GetRightAsync(code);
                    if (!right.CanView)
                        error = $"Нет прав на просмотр: «{Text}».";
                    else if (code == RightCode && !IsDisposed)
                    {
                        rightsRead = true;
                        ChangeRight(right);
                    }
                }
                catch (Exception ex)
                {
                    error = ex.Message;
                }
            }

            if (IsDisposed) return;
            if (error == null)
            {
                Show();
                return;
            }
            MessageBox.Show(MdiParent, error, "Нет доступа", MessageBoxButtons.OK, MessageBoxIcon.Warning);
            Dispose();
        }

        /// <summary>
        /// Shift+F11 — имя класса и заголовок формы. Обрабатывается здесь, а не в KeyDown: KeyDown формы
        /// не приходит, пока фокус в поле или гриде.
        /// </summary>
        protected override bool ProcessCmdKey(ref Message msg, Keys keyData)
        {
            if (keyData == (Keys.Shift | Keys.F11))
            {
                MessageBox.Show(this, $"Класс: {GetType().FullName}\nЗаголовок: {Text}", "Сведения о форме",
                    MessageBoxButtons.OK, MessageBoxIcon.Information);
                return true;
            }
            return base.ProcessCmdKey(ref msg, keyData);
        }
    }
}
