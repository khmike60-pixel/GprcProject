namespace GrpcWinForms.Objects.DocumentTypes.Views.Forms
{
    /// <summary>
    /// Дерево с флажками. Двойной щелчок по флажку меняет его на экране без события (особенность TreeView),
    /// поэтому он обрабатывается как обычный щелчок.
    /// </summary>
    public class CheckTree : TreeView
    {
        private const int WmLButtonDown = 0x0201;
        private const int WmLButtonDblClk = 0x0203;

        protected override void WndProc(ref Message m)
        {
            if (m.Msg == WmLButtonDblClk) m.Msg = WmLButtonDown;
            base.WndProc(ref m);
        }
    }
}
