// ThunderFord • single-source Windows launcher, C# 5 / .NET Framework 4.8.
// Build as a Windows application with System.Windows.Forms and System.Drawing.
using System;
using System.ComponentModel;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;
using System.Runtime.InteropServices;
using System.Security;
using System.Text.RegularExpressions;
using System.Windows.Forms;

[assembly: System.Runtime.Versioning.TargetFramework(".NETFramework,Version=v4.8")]
[assembly: System.Reflection.AssemblyTitle("Гром за рекой")]

namespace ThunderFord
{
    // Discover immediate local siblings only. No recursion, current-directory
    // fallback, shell commands, shortcuts or persisted installation paths.
    internal sealed class Release
    {
        private const string Prefix = "ThunderFord-";
        private static readonly Regex Triple = new Regex(
            @"\A[0-9]+\.[0-9]+\.[0-9]+\z", RegexOptions.CultureInvariant);

        internal readonly Version Number;
        internal readonly string Root;
        internal readonly string GameDirectory;
        internal readonly string Executable;

        private Release(string root, Version number)
        {
            Root = root;
            Number = number;
            GameDirectory = Path.Combine(root, "ThunderFord");
            Executable = Path.Combine(GameDirectory, "ThunderFord.exe");
        }

        internal static bool TryNumber(string name, out Version number)
        {
            number = null;
            if (!name.StartsWith(Prefix, StringComparison.OrdinalIgnoreCase)) return false;
            string tag = name.Substring(Prefix.Length);
            return Triple.IsMatch(tag) && Version.TryParse(tag, out number);
        }

        private static bool Plain(string path, bool directory)
        {
            try
            {
                FileAttributes a = File.GetAttributes(path);
                return (a & (FileAttributes.ReparsePoint | FileAttributes.Offline)) == 0
                    && ((a & FileAttributes.Directory) != 0) == directory
                    && (directory || String.Equals(Path.GetFileName(path), "READY.txt",
                        StringComparison.OrdinalIgnoreCase) || new FileInfo(path).Length > 0);
            }
            catch (IOException) { return false; }
            catch (UnauthorizedAccessException) { return false; }
            catch (SecurityException) { return false; }
        }

        private static bool LocalFolder(string folder)
        {
            string drive = Path.GetPathRoot(folder);
            if (String.IsNullOrEmpty(drive) || drive.Length != 3 || drive[1] != ':') return false;
            DriveType type = new DriveInfo(drive).DriveType;
            if (type == DriveType.Network || type == DriveType.Unknown ||
                type == DriveType.NoRootDirectory) return false;

            // Check ancestors in order, before traversing any junction.
            string step = drive;
            foreach (string part in folder.Substring(drive.Length).Split(Path.DirectorySeparatorChar))
            {
                if (part.Length == 0) continue;
                step = Path.Combine(step, part);
                if (!Plain(step, true)) return false;
            }
            return true;
        }

        internal bool Ready()
        {
            return Plain(Root, true) && Plain(GameDirectory, true)
                && Plain(Executable, false)
                && Plain(Path.Combine(GameDirectory, "ThunderFord.pck"), false)
                && Plain(Path.Combine(Root, "READY.txt"), false);
        }

        internal static Release Newest(string folder, out bool readable)
        {
            readable = false;
            try
            {
                if (!LocalFolder(folder)) return null;
                Release best = null;
                foreach (string path in Directory.EnumerateDirectories(
                    folder, Prefix + "*", SearchOption.TopDirectoryOnly))
                {
                    Version number;
                    if (!TryNumber(Path.GetFileName(path), out number)) continue;
                    if (best != null)
                    {
                        int order = number.CompareTo(best.Number);
                        // Stable tie break for differently zero-padded versions.
                        if (order < 0 || (order == 0 && String.CompareOrdinal(path, best.Root) >= 0))
                            continue;
                    }
                    try
                    {
                        Release candidate = new Release(path, number);
                        if (candidate.Ready()) best = candidate;
                    }
                    catch (PathTooLongException) { continue; }
                }
                readable = true;
                return best;
            }
            catch (IOException) { return null; }
            catch (UnauthorizedAccessException) { return null; }
            catch (SecurityException) { return null; }
        }

        internal ProcessStartInfo StartInfo()
        {
            return new ProcessStartInfo
            {
                FileName = Executable,
                WorkingDirectory = GameDirectory,
                Arguments = String.Empty,
                UseShellExecute = false
            };
        }
    }

    internal enum Phase { Missing, Ready, Starting, Playing, Error }

    internal sealed class Launcher : Form
    {
        private const string Title = "ГРОМ ЗА РЕКОЙ";
        private readonly string folder = AppDomain.CurrentDomain.BaseDirectory;
        private readonly Timer polling = new Timer();
        private readonly Stopwatch cooldown = new Stopwatch();
        private readonly Label state = new StatusLine();
        private readonly Label version = new StatusLine();
        private readonly PlayButton play = new PlayButton();
        private readonly ToolTip tips = new ToolTip();
        private readonly float scale;
        private readonly Bitmap poster;
        private readonly Icon emblem;
        private readonly Font headingFont, versionFont, playFont;
        private Process child;
        private Release running;
        private string failedRoot, failure;
        private bool starting;
        private Phase phase;

        [DllImport("user32.dll")]
        private static extern bool SetProcessDPIAware();

        [DllImport("user32.dll")]
        private static extern bool DestroyIcon(IntPtr icon);

        [DllImport("dwmapi.dll")]
        private static extern int DwmSetWindowAttribute(
            IntPtr window, int attribute, ref int value, int size);

        [STAThread]
        private static void Main()
        {
            SetProcessDPIAware();
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            using (Launcher window = new Launcher()) Application.Run(window);
        }

        private int Px(int units) { return (int)Math.Round(units * scale); }

        internal Launcher()
        {
            AutoScaleMode = AutoScaleMode.None;
            FormBorderStyle = FormBorderStyle.FixedSingle;
            MaximizeBox = false;
            StartPosition = FormStartPosition.CenterScreen;
            Text = "Гром за рекой";
            AccessibleName = Title;
            DoubleBuffered = true;

            Rectangle room = Screen.FromPoint(System.Windows.Forms.Cursor.Position).WorkingArea;
            using (Graphics g = Graphics.FromHwnd(IntPtr.Zero))
            {
                float preferred = g.DpiX / 96f * Math.Max(1f, SystemFonts.MessageBoxFont.SizeInPoints / 9f);
                float fit = Math.Min((room.Width - 32) / 704f, (room.Height - 72) / 388f);
                scale = Math.Max(0.5f, Math.Min(preferred, fit));
            }
            ClientSize = new Size(Px(704), Px(388));
            poster = Poster.Create(Px(704), Px(300));
            emblem = MakeIcon();
            Icon = emblem;

            headingFont = new Font("Segoe UI", 20f * scale, FontStyle.Bold, GraphicsUnit.Pixel);
            versionFont = new Font("Segoe UI", 15f * scale, FontStyle.Regular, GraphicsUnit.Pixel);
            playFont = new Font("Segoe UI", 25f * scale, FontStyle.Bold, GraphicsUnit.Pixel);
            state.Font = headingFont;
            version.Font = versionFont;
            state.SetBounds(Px(66), Px(316), Px(371), Px(29));
            version.SetBounds(Px(66), Px(345), Px(371), Px(24));
            play.Font = playFont;
            play.SetBounds(Px(450), Px(318), Px(234), Px(52));
            play.Enabled = false;
            play.Click += LaunchClicked;
            Controls.AddRange(new Control[] { state, version, play });
            ApplyPalette();

            polling.Interval = 1500;
            polling.Tick += delegate { RefreshState(); };
            Shown += delegate { RefreshState(); polling.Start(); };
            Activated += delegate { RefreshState(); };
        }

        private static Icon MakeIcon()
        {
            using (Bitmap b = new Bitmap(48, 48))
            using (Graphics g = Graphics.FromImage(b))
            {
                g.SmoothingMode = SmoothingMode.AntiAlias;
                Poster.Stripes(g, 1f, 12f, 46f, 24f, PlayButton.Orange);
                IntPtr handle = b.GetHicon();
                try { return (Icon)System.Drawing.Icon.FromHandle(handle).Clone(); }
                finally { DestroyIcon(handle); }
            }
        }

        protected override void OnHandleCreated(EventArgs e)
        {
            base.OnHandleCreated(e);
            CaptionTheme();
        }

        private void CaptionTheme()
        {
            // Keep the OS caption, system menu, minimize and close controls.
            if (!IsHandleCreated) return;
            try
            {
                int dark = SystemInformation.HighContrast ? 0 : 1;
                if (DwmSetWindowAttribute(Handle, 20, ref dark, 4) != 0)
                    DwmSetWindowAttribute(Handle, 19, ref dark, 4);
            }
            catch (DllNotFoundException) { }
            catch (EntryPointNotFoundException) { }
        }

        private void ApplyPalette()
        {
            bool hc = SystemInformation.HighContrast;
            BackColor = hc ? SystemColors.Window : Color.FromArgb(31, 31, 32);
            state.ForeColor = hc ? SystemColors.WindowText : Color.FromArgb(255, 241, 219);
            version.ForeColor = hc ? SystemColors.WindowText : Color.FromArgb(205, 202, 197);
            state.BackColor = version.BackColor = play.BackColor = BackColor;
            Invalidate(true);
        }

        protected override void OnSystemColorsChanged(EventArgs e)
        {
            base.OnSystemColorsChanged(e);
            CaptionTheme();
            if (play != null) ApplyPalette();
        }

        protected override bool ProcessCmdKey(ref Message msg, Keys keyData)
        {
            if (keyData == Keys.F5) { RefreshState(); return true; }
            return base.ProcessCmdKey(ref msg, keyData);
        }

        private bool CoolingDown()
        {
            return cooldown.IsRunning && cooldown.ElapsedMilliseconds < Math.Max(800, SystemInformation.DoubleClickTime);
        }

        private void Present(Phase next, string heading, string detail, bool allowPlay)
        {
            if (phase != next || state.Text != heading || version.Text != detail)
            {
                phase = next;
                version.Text = detail;
                state.Text = heading;
                play.AccessibleDescription = heading + ". " + detail;
                tips.SetToolTip(version, detail);
                tips.SetToolTip(state, heading + ". " + detail + ". F5 — проверить ещё раз.");
                Invalidate();
            }
            bool enabled = allowPlay && !starting && !CoolingDown();
            if (enabled && !play.Enabled)
            {
                play.Enabled = true;
                if (ContainsFocus || ActiveForm == this) play.Focus();
            }
            else if (!enabled) play.Enabled = false;
        }

        private void RefreshState()
        {
            if (starting || IsDisposed || Disposing) return;
            if (child != null)
            {
                try
                {
                    if (!child.HasExited)
                    {
                        Present(Phase.Playing, "Игра запущена", "Версия " + running.Number, false);
                        return;
                    }
                }
                catch (Win32Exception) { UnknownProcess(); return; }
                catch (InvalidOperationException) { UnknownProcess(); return; }
                child.Dispose();
                child = null;
                running = null;
            }

            bool readable;
            Release best = Release.Newest(folder, out readable);
            if (best == null)
            {
                failedRoot = null;
                if (readable)
                    Present(Phase.Missing, "Нет готовой версии", "READY.txt · ThunderFord.exe · ThunderFord.pck", false);
                else
                    Present(Phase.Error, "Папка недоступна", "Проверьте доступ к локальной папке игры", false);
                return;
            }
            string detail = "Версия " + best.Number;
            if (failedRoot == best.Root)
                Present(Phase.Error, "Не удалось запустить", detail + "  ·  " + failure, true);
            else
            {
                failedRoot = null;
                Present(Phase.Ready, "Готово к запуску", detail, true);
            }
        }

        private void UnknownProcess()
        {
            Present(Phase.Error, "Проверка состояния игры", "Версия " + running.Number, false);
        }

        // Only a user activation of the real button reaches Process.Start.
        private void LaunchClicked(object sender, EventArgs e)
        {
            if (starting || child != null || !play.Enabled || CoolingDown()) return;
            starting = true;
            play.Enabled = false;
            failedRoot = null;
            try
            {
                bool readable;
                Release best = Release.Newest(folder, out readable);
                if (best == null || !readable) return;
                Present(Phase.Starting, "Запуск игры…", "Версия " + best.Number, false);
                Update();
                try
                {
                    // The installer may have withdrawn its marker during repaint.
                    if (!best.Ready()) return;
                    child = Process.Start(best.StartInfo());
                    if (child != null) running = best;
                    else Fail(best, "Повторите попытку");
                }
                catch (Win32Exception ex) { Fail(best, "Код Windows " + ex.NativeErrorCode); }
                catch (InvalidOperationException) { Fail(best, "Проверьте файлы игры"); }
                catch (IOException) { Fail(best, "Проверьте файлы игры"); }
                catch (UnauthorizedAccessException) { Fail(best, "Нет доступа"); }
                catch (SecurityException) { Fail(best, "Нет доступа"); }
            }
            finally
            {
                cooldown.Restart();
                starting = false;
                RefreshState();
            }
        }

        private void Fail(Release build, string reason)
        {
            failedRoot = build.Root;
            failure = reason;
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            base.OnPaint(e);
            if (poster == null) return;
            Graphics g = e.Graphics;
            bool hc = SystemInformation.HighContrast;
            if (hc)
                Poster.ContrastTitle(g, poster.Width, poster.Height);
            else
                g.DrawImageUnscaled(poster, 0, 0);

            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.ScaleTransform(scale, scale);
            Color accent = hc ? SystemColors.WindowText : PlayButton.Orange;
            using (Pen pen = new Pen(accent, 2.6f))
            {
                pen.StartCap = pen.EndCap = LineCap.Round;
                pen.LineJoin = LineJoin.Round;
                g.DrawEllipse(pen, 21, 328, 31, 31);
                if (phase == Phase.Ready)
                    g.DrawLines(pen, new Point[] { new Point(29, 344), new Point(34, 349), new Point(44, 338) });
                else if (phase == Phase.Playing || phase == Phase.Starting)
                {
                    for (int i = -1; i <= 1; i++)
                    {
                        int h = i == 0 ? 7 : 4;
                        g.DrawLine(pen, 36 + 6*i, 344 - h, 36 + 6*i, 344 + h);
                    }
                }
                else
                {
                    g.DrawLine(pen, 36.5f, 336f, 36.5f, 345f);
                    g.DrawLine(pen, 36.5f, 350f, 36.5f, 351f);
                }
            }
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing && !IsDisposed)
            {
                polling.Dispose();
                tips.Dispose();
                if (child != null) child.Dispose(); // Detach. Never terminate the game.
                if (poster != null) poster.Dispose();
                if (emblem != null) emblem.Dispose();
                if (headingFont != null) headingFont.Dispose();
                if (versionFont != null) versionFont.Dispose();
                if (playFont != null) playFont.Dispose();
            }
            base.Dispose(disposing);
        }
    }

    internal sealed class StatusLine : Label
    {
        internal StatusLine()
        {
            AutoSize = false;
            AutoEllipsis = true;
            TextAlign = ContentAlignment.MiddleLeft;
            UseMnemonic = false;
            AccessibleRole = AccessibleRole.StaticText;
        }

        protected override void OnTextChanged(EventArgs e)
        {
            base.OnTextChanged(e);
            AccessibleName = Text;
            if (IsHandleCreated) AccessibilityNotifyClients(AccessibleEvents.NameChange, -1);
        }
    }

    // Keep the standard WinForms click, keyboard and accessibility semantics.
    internal sealed class PlayButton : Button
    {
        internal static readonly Color Orange = Color.FromArgb(255, 115, 26);
        private bool hover, down;

        internal PlayButton()
        {
            Text = "Запуск";
            AccessibleName = Text;
            AccessibleRole = AccessibleRole.PushButton;
            TabStop = true;
            UseMnemonic = false;
            FlatStyle = FlatStyle.Flat;
            FlatAppearance.BorderSize = 0;
            Cursor = Cursors.Hand;
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint |
                ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true);
        }

        protected override void OnMouseEnter(EventArgs e) { hover = true; base.OnMouseEnter(e); Invalidate(); }
        protected override void OnMouseLeave(EventArgs e) { hover = false; base.OnMouseLeave(e); Invalidate(); }
        protected override void OnMouseDown(MouseEventArgs e)
        {
            down = e.Button == MouseButtons.Left;
            base.OnMouseDown(e);
            Invalidate();
        }
        protected override void OnMouseUp(MouseEventArgs e) { down = false; base.OnMouseUp(e); Invalidate(); }
        protected override void OnKeyDown(KeyEventArgs e)
        {
            if (e.KeyCode == Keys.Space) { down = true; Invalidate(); }
            base.OnKeyDown(e);
        }
        protected override void OnKeyUp(KeyEventArgs e) { down = false; base.OnKeyUp(e); Invalidate(); }
        protected override void OnGotFocus(EventArgs e) { base.OnGotFocus(e); Invalidate(); }
        protected override void OnLostFocus(EventArgs e) { down = false; base.OnLostFocus(e); Invalidate(); }
        protected override void OnEnabledChanged(EventArgs e)
        {
            down = false;
            base.OnEnabledChanged(e);
            Invalidate();
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.Clear(BackColor);
            g.SmoothingMode = SmoothingMode.AntiAlias;
            bool hc = SystemInformation.HighContrast;
            bool pressed = down && (hover || !Capture);
            Color bg = !Enabled ? Color.FromArgb(65, 65, 66) :
                pressed ? Color.FromArgb(240, 93, 10) : hover ? Color.FromArgb(255, 146, 55) : Orange;
            Color fg = Enabled ? Color.FromArgb(19, 18, 17) : Color.FromArgb(218, 216, 213);
            if (hc)
            {
                bg = Enabled ? SystemColors.Highlight : SystemColors.Control;
                fg = Enabled ? SystemColors.HighlightText : SystemColors.GrayText;
            }

            float u = Height / 52f;
            using (GraphicsPath shape = Poster.Rounded(0, 0, Width - 1, Height - 1, 6 * u))
            using (SolidBrush fill = new SolidBrush(bg))
                g.FillPath(fill, shape);
            if (Focused && Enabled)
            {
                using (GraphicsPath ring = Poster.Rounded(4 * u, 4 * u,
                    Width - 1 - 8 * u, Height - 1 - 8 * u, 3 * u))
                using (Pen p = new Pen(fg, Math.Max(2f, 2 * u)))
                    g.DrawPath(p, ring);
            }

            const TextFormatFlags flags = TextFormatFlags.SingleLine | TextFormatFlags.NoPadding |
                TextFormatFlags.NoPrefix | TextFormatFlags.VerticalCenter;
            int tw = TextRenderer.MeasureText(g, Text, Font, ClientSize, flags).Width;
            float x = (Width - tw - 32 * u) * 0.5f;
            int dy = pressed ? (int)Math.Ceiling(u) : 0;
            float y = Height * 0.5f + dy;
            using (SolidBrush ink = new SolidBrush(fg))
                g.FillPolygon(ink, new PointF[] { new PointF(x, y - 11*u),
                    new PointF(x + 19*u, y), new PointF(x, y + 11*u) });
            int left = (int)Math.Round(x + 32 * u);
            TextRenderer.DrawText(g, Text, Font, new Rectangle(left, dy, Width - left, Height), fg, flags);
        }
    }

    // Original vector poster. The reference PNG is neither loaded nor embedded.
    // The scene uses a 1660 x 704 artboard, beginning below the reference caption.
    internal sealed class Poster
    {
        private readonly Graphics g;
        private const int Ink = 0x111114, Ember = 0xFF7725, Paper = 0xFFE5C2;
        private Poster(Graphics canvas) { g = canvas; }

        private static Color Rgb(int rgb) { return Color.FromArgb(255, Color.FromArgb(rgb)); }

        internal static GraphicsPath Rounded(float x, float y, float w, float h, float radius)
        {
            float d = radius * 2;
            GraphicsPath p = new GraphicsPath();
            p.AddArc(x, y, d, d, 180, 90);
            p.AddArc(x + w - d, y, d, d, 270, 90);
            p.AddArc(x + w - d, y + h - d, d, d, 0, 90);
            p.AddArc(x, y + h - d, d, d, 90, 90);
            p.CloseFigure();
            return p;
        }

        internal static void Stripes(Graphics canvas, float x, float y, float w, float h, Color color)
        {
            using (SolidBrush brush = new SolidBrush(color))
            {
                float u = w / 10f;
                for (int i = 0; i < 3; ++i)
                {
                    float left = x + i * 2.9f * u;
                    canvas.FillPolygon(brush, new PointF[] {
                        new PointF(left, y + h), new PointF(left + 2.3f*u, y),
                        new PointF(left + 4.2f*u, y), new PointF(left + 1.9f*u, y + h) });
                }
            }
        }

        internal static Bitmap Create(int width, int height)
        {
            Bitmap result = new Bitmap(width, height, PixelFormat.Format32bppPArgb);
            using (Bitmap art = new Bitmap(1660, 704, PixelFormat.Format32bppPArgb))
            {
                using (Graphics canvas = Graphics.FromImage(art))
                {
                    canvas.SmoothingMode = SmoothingMode.AntiAlias;
                    canvas.TranslateTransform(0, -50);
                    Poster scene = new Poster(canvas);
                    scene.Sky();
                    scene.Valley();
                    scene.Tank();
                    scene.Bank();
                    scene.Lettering();
                    scene.Grain();
                }
                using (Graphics output = Graphics.FromImage(result))
                using (ImageAttributes edges = new ImageAttributes())
                {
                    edges.SetWrapMode(WrapMode.TileFlipXY);
                    output.InterpolationMode = InterpolationMode.HighQualityBicubic;
                    output.PixelOffsetMode = PixelOffsetMode.HighQuality;
                    output.DrawImage(art, new Rectangle(0, 0, width, height),
                        0, 0, art.Width, art.Height, GraphicsUnit.Pixel, edges);
                }
            }
            return result;
        }

        internal static void ContrastTitle(Graphics canvas, int width, int height)
        {
            using (Font type = new Font("Segoe UI", height * 0.17f, FontStyle.Bold, GraphicsUnit.Pixel))
                TextRenderer.DrawText(canvas, "ГРОМ ЗА РЕКОЙ", type, new Rectangle(0, 0, width, height),
                    SystemColors.WindowText, TextFormatFlags.VerticalCenter | TextFormatFlags.HorizontalCenter);
        }

        private static Point[] Points(int[] xy)
        {
            Point[] p = new Point[xy.Length / 2];
            for (int i = 0; i < p.Length; ++i) p[i] = new Point(xy[2*i], xy[2*i+1]);
            return p;
        }

        private void Fill(int c, params int[] xy)
        {
            using (SolidBrush b = new SolidBrush(Rgb(c))) g.FillPolygon(b, Points(xy));
        }

        private void Stroke(int c, float width, params int[] xy)
        {
            using (Pen p = new Pen(Rgb(c), width))
            {
                p.LineJoin = LineJoin.Round;
                g.DrawLines(p, Points(xy));
            }
        }

        private void Oval(int c, int x, int y, int rx, int ry)
        {
            using (SolidBrush b = new SolidBrush(Rgb(c))) g.FillEllipse(b, x-rx, y-ry, 2*rx, 2*ry);
        }

        private void Block(int c, int x, int y, int w, int h, int corner)
        {
            using (SolidBrush b = new SolidBrush(Rgb(c)))
            using (GraphicsPath path = Rounded(x, y, w, h, corner)) g.FillPath(b, path);
        }

        private void Grain()
        {
            Random seed = new Random(486);
            using (Bitmap paper = new Bitmap(128, 128))
            {
                for (int y = 0; y < 128; ++y)
                    for (int x = 0; x < 128; ++x)
                    {
                        int tone = seed.Next(3) == 0 ? 255 : 0;
                        paper.SetPixel(x, y, Color.FromArgb(seed.Next(13), tone, tone, tone));
                    }
                using (TextureBrush b = new TextureBrush(paper)) g.FillRectangle(b, 0, 50, 1660, 704);
            }
        }

        private void Sky()
        {
            g.Clear(Rgb(Ink));
            using (GraphicsPath light = new GraphicsPath())
            {
                light.AddEllipse(320, -74, 1900, 1248);
                using (PathGradientBrush b = new PathGradientBrush(light))
                {
                    b.CenterColor = Rgb(0xFF7626);
                    b.SurroundColors = new Color[] { Rgb(Ink) };
                    g.FillPath(b, light);
                }
            }
            Oval(0xFF7826, 1309, 304, 182, 181);
            Fill(0xA34C28, 751,133, 805,127, 842,130, 889,115, 925,119, 948,123,
                1010,124, 972,128, 1055,132, 912,135, 954,141, 804,140, 829,135);
            Fill(0xB4572B, 635,222, 689,216, 717,210, 750,211, 785,203, 841,208,
                809,213, 780,216, 881,223, 739,223, 744,219);
            Fill(0xD86629, 1416,175, 1479,162, 1505,164, 1543,151, 1568,141,
                1513,138, 1593,130, 1634,119, 1660,121, 1660,162, 1581,165, 1629,170);
            Fill(0xD3662B, 1032,269, 1097,257, 1124,262, 1145,258, 1217,269, 1148,269, 1179,274);
            Bird(1008,225,18);
            Bird(965,246,16);
            Bird(1045,249,15);
            Bird(1009,266,12);
        }

        private void Bird(int x, int y, int r)
        {
            Fill(Ink, x-r,y-r/3, x-r/2,y-r/3, x,y-1, x+r/2,y-r/2, x+r,y-r/2,
                x+r/2,y-r/5, x+3,y+2, x+6,y+6, x-2,y+4, x-r/2,y-1);
        }

        private void Fir(int x, int foot, int h, int c)
        {
            int top = foot-h;
            Stroke(c, Math.Max(1,h/22), x,foot, x,top+h/6);
            for (int i = 1; i <= 6; ++i)
            {
                int w = h*(3+i)/36;
                int y = top+h*i/7;
                int t = y-h/5;
                Fill(c, x,t, x+w/2,y-h/14, x+w/3,y-h/14, x+w,y, x+w/3,y-h/60,
                    x+w/2,y+h/28, x,y, x-w*3/4,y+h/30, x-w/2,y-h/24, x-w,y-h/25);
            }
        }

        private void Valley()
        {
            Random r = new Random(731);
            int[] ridge = { 390,498, 659,408, 708,409, 847,449, 971,419, 1033,429,
                1155,402, 1352,392, 1519,331, 1615,267, 1660,293, 1660,640, 390,640 };
            Fill(0x79402E, ridge);
            for (int i = 2; i < ridge.Length - 4; i += 2)
            {
                int left = ridge[i-2], span = ridge[i]-left;
                for (int x = left; x < ridge[i]; x += r.Next(3,8))
                {
                    int y = ridge[i-1] + (x-left)*(ridge[i+1]-ridge[i-1])/span;
                    Fir(x, y+3, r.Next(5,17), 0x79402E);
                }
            }
            Fill(0x57342A, 350,622, 563,512, 706,506, 927,453, 1032,477, 1152,446,
                1295,463, 1517,379, 1613,301, 1660,315, 1660,654);
            for (int x = 1490; x < 1700; x += 19)
                Fir(x, 421-(x-1490)/2, r.Next(38,110), 0x362321);
            Fir(1604,406,184,Ink);
            Fir(1558,436,132,0x231B1B);
            Fir(1652,423,138,0x211A1A);
            Fill(0x2D2322, 260,644, 420,528, 605,483, 710,499, 839,541, 991,593, 1053,639);
            for (int x = 552; x < 959; x += 11)
            {
                int y = (int)(494 + Math.Max(0,x-663)*0.34);
                Fir(x, y+24, r.Next(18,65), 0x2D2322);
            }
            Fir(666,521,77,0x201A1C);
            Fir(721,534,81,0x201A1C);

            // Haze, the far river bend and broken horizontal reflections.
            using (LinearGradientBrush haze = new LinearGradientBrush(new Rectangle(0,455,1660,152),
                Color.FromArgb(0, 243, 150, 92), Color.FromArgb(136, 243, 150, 92), 90f))
                g.FillRectangle(haze, 0,455,1660,151);
            Fill(0x684338, 100,650, 939,601, 1272,601, 1057,757, 100,757);
            Fill(0xFB772A, 824,600, 1063,603, 934,606, 957,608, 779,618, 751,628,
                679,632, 735,642, 692,656, 743,679, 705,705, 763,729, 633,755,
                447,755, 633,735, 679,717, 605,698, 694,681, 625,662, 652,644,
                562,622, 889,607);
            for (int i = 0; i < 160; ++i)
            {
                int y = r.Next(613,753);
                int x = r.Next(302,986);
                int color = i%3 == 0 ? 0x2B2020 : 0x8D5640;
                Stroke(color, r.Next(1,4), x,y, x+r.Next(15,106),y);
            }
            for (int i = 0; i < 60; ++i)
            {
                int x = r.Next(570,713);
                int y = r.Next(620,752);
                Stroke(0xFF893A, r.Next(1,4), x,y, x+r.Next(12,86),y);
            }
            Fill(0x191719, 0,460, 418,521, 573,575, 701,581, 790,601, 845,609,
                548,618, 679,646, 486,651, 607,668, 325,684, 518,699, 210,754, 0,754);
            for (int x = 422; x < 799; x += r.Next(7,17))
            {
                int crest = x < 560 ? 529 + (x-422)/3 : 575 + (x-560)/11;
                Fir(x, crest+10, r.Next(14,32), 0x191719);
            }
            for (int i = 0; i < 46; ++i)
            {
                int x = r.Next(240,542);
                int y = r.Next(647,750);
                Stroke(0x241D20, r.Next(2,7), x,y, x+r.Next(48,147),y);
            }
            using (LinearGradientBrush shade = new LinearGradientBrush(new Rectangle(205,0,635,900),
                Rgb(Ink), Color.FromArgb(0,17,17,20), 0f))
            {
                using (SolidBrush b = new SolidBrush(Rgb(Ink))) g.FillRectangle(b,0,50,206,704);
                g.FillRectangle(shade,205,50,634,704);
            }
        }

        // Hand-lettered Cyrillic wordmark. Its counters stay crisp at small sizes
        // and its proportions do not depend on an installed display font.
        private void Lettering()
        {
            Stripes(g,56,122,92,36,Rgb(Ember));
            Fill(Ember, 153,143, 345,143, 345,147, 150,147);
            Fill(Paper, 56,187, 125,187, 125,221, 94,221, 94,352, 56,352);
            Block(Paper,135,187,86,108,21);
            Fill(Paper, 135,187, 173,187, 173,352, 135,352);
            Block(Ink,172,220,13,42,4);
            Block(Paper,231,187,87,165,22);
            Block(Ink,268,220,13,99,5);
            Fill(Paper, 332,352, 332,187, 370,187, 394,254, 418,187, 456,187, 456,352,
                421,352, 421,274, 394,353, 367,274, 367,352);

            Block(Ember,56,374,68,65,17);
            Block(Ember,56,431,68,72,17);
            Fill(Ink, 54,402, 94,402, 94,476, 54,476);
            Block(Ember,56,393,29,21,4);
            Block(Ember,56,460,29,21,4);
            Block(Ember,68,424,39,24,3);
            Fill(Ember, 130,503, 151,374, 190,374, 211,503, 182,503, 179,479, 161,479, 159,503);
            Fill(Ink, 165,454, 171,406, 176,454);
            Block(Ember,246,374,67,84,17);
            Fill(Ember, 246,374, 275,374, 275,503, 246,503);
            Block(Ink,274,400,11,32,3);
            Fill(Ember, 322,374, 376,374, 376,401, 351,401, 351,423, 373,423,
                373,449, 351,449, 351,476, 377,476, 377,503, 322,503);
            Fill(Ember, 386,374, 415,374, 415,422, 431,374, 460,374, 440,433,
                460,503, 429,503, 415,455, 415,503, 386,503);
            Block(Ember,464,374,68,129,17);
            Block(Ink,493,400,11,77,4);
            Fill(Ember, 542,374, 569,374, 569,432, 590,374, 616,374, 616,503, 589,503,
                589,446, 568,503, 542,503);
            Fill(Ember, 555,348, 571,348, 575,353, 583,353, 587,348, 603,348,
                600,358, 594,365, 586,368, 572,368, 564,365, 558,358);
        }

        private void Wheel(int x, int y, int w, int h)
        {
            Oval(0x693A25,x-2,y-2,w,h);
            Oval(0x251B1B,x,y,w-1,h-1);
            Oval(0x0A0B0D,x+2,y+3,w-5,h-7);
            Oval(0x573123,x-1,y,w/2,h/2);
            Oval(0x161415,x+1,y+2,w/2-1,h/2-1);
            Oval(0x78432B,x-1,y,3,7);
            Stroke(0xA15129,2,x-w+1,y-4,x-w+3,y-h/2,x-w/2,y-h+4);
        }

        private void Tread(int x, int y, int w, int color)
        {
            Fill(Ink, x-2,y-1, x+w+3,y-2, x+w+1,y+12, x,y+13);
            Stroke(color,3,x,y, x+w,y-1);
            Stroke(0x794027,2,x+2,y+10, x+w-2,y+9);
            for (int i = 3; i < w-2; i += 11)
                Stroke(color,2,x+i,y+2, x+i-1,y+7);
        }

        private void Tank()
        {
            const int Steel = 0x211A19, Rim = 0xA94F26, Light = 0xF57529;
            // Undercarriage, far track and the running gear on the shaded flank.
            Fill(0x0A0B0D, 960,518, 1006,473, 1490,460, 1608,511, 1594,602,
                1352,647, 1048,645, 981,588);
            Fill(0x161414, 974,510, 1013,508, 1025,555, 1114,635, 1044,637, 969,571);
            for (int i = 0; i < 7; i++)
                Tread(963 + Math.Max(0,i-2)*12, 524+i*16, 46, i < 3 ? Light : 0x753A20);
            Fill(0x090B0C, 1242,532, 1285,467, 1598,504, 1619,556,
                1583,616, 1331,646, 1267,593);
            for (int i = 0; i < 24; ++i)
            {
                int x = 1309 + 12*i;
                int y = 484 + i*3/2;
                Stroke(0x613726,4, x,y, x+6,y+1, x+8,y+6);
            }
            Wheel(1316,534,21,42);
            Wheel(1592,550,18,33);
            for (int i = 0; i < 6; ++i)
                Wheel(1362+40*i,584-2*i,21-i/2,43-2*i);
            for (int i = 0; i < 3; ++i)
                Wheel(1385+76*i,518+5*i,8,13);
            for (int i = 0; i < 7; ++i)
                Tread(1238 + Math.Max(0,i-2)*11, 518+i*16, 57, i < 3 ? Light : 0x70391F);

            // Engine deck, tool box, turret race, roof hatches and aerial.
            Fill(Ink, 1006,519, 1094,443, 1207,433, 1219,409, 1448,406,
                1457,423, 1576,435, 1605,498, 1330,470);
            Fill(0x492C20, 1326,432, 1516,446, 1536,480, 1328,459);
            Fill(Steel, 1450,444, 1503,450, 1518,471, 1444,463);
            Stroke(0x85472D,3, 1414,433, 1423,468, 1437,470, 1428,437);
            Fill(Ink, 1510,427, 1531,423, 1601,434, 1611,447, 1612,487, 1526,478);
            Stroke(Rim,3, 1513,444, 1513,427, 1533,422, 1599,433, 1607,443);
            Stroke(0x573423,3, 1540,427, 1540,468, 1600,477, 1599,436);
            Stroke(0x693F2C,3, 1534,441, 1601,450);
            Stroke(0x563224,4, 1570,428, 1572,472);
            Stroke(Ink,3, 1441,210, 1442,337);
            Block(Ink,1436,322,12,23,3);
            Fill(Ink, 1225,354, 1230,338, 1260,335, 1265,343, 1276,334,
                1302,332, 1311,343, 1316,328, 1421,322, 1426,347);
            Stroke(Light,3, 1233,339, 1256,336, 1260,340, 1271,339, 1275,334, 1299,332);
            Oval(Ink,1372,313,48,10);
            Fill(Ink, 1324,313, 1419,314, 1420,334, 1322,343);
            Fill(0x66351F, 1325,315, 1361,311, 1395,312, 1407,322, 1330,326);
            Stroke(Light,3, 1321,327, 1324,312, 1350,307, 1397,305);
            Stroke(0x99532F,3, 1321,330, 1362,325, 1417,326);
            for (int i = 0; i < 4; i++) Block(Ink,1333+i*21,314-i,14,8,2);
            Oval(Ink,1325,307,6,7);

            // Turret facets, illuminated mantlet and a long foreshortened barrel.
            Fill(0x0D0F11, 1174,415, 1199,357, 1274,345, 1394,331, 1472,346,
                1488,412, 1450,423, 1261,435, 1204,434);
            Fill(0x573222, 1194,378, 1200,358, 1389,332, 1409,406, 1264,411);
            Fill(0x30211C, 1274,355, 1343,343, 1348,406, 1266,409);
            Fill(0x3E2921, 1347,344, 1391,336, 1406,407, 1351,405);
            Fill(0x1A1718, 1397,335, 1435,342, 1453,409, 1412,407);
            Stroke(0x533022,3, 1436,344, 1457,413, 1478,412);
            Stroke(Light,4, 1196,361, 1271,349, 1394,331, 1468,345);
            Stroke(0xBF622D,3, 1275,350, 1269,408);
            Block(Ink,1369,349,18,16,3);
            Stroke(0x8B4F31,2, 1369,364, 1368,349, 1383,349);
            Fill(Light, 1171,413, 1198,360, 1268,351, 1245,385, 1237,418);
            Fill(Ink, 1174,418, 1185,364, 1224,365, 1239,409, 1253,408,
                1259,361, 1266,355, 1259,416, 1225,425);
            Stroke(0xAA5023,3, 1171,419, 1231,424, 1266,417);
            for (int i = 0; i < 4; ++i)
                Oval(Ink,1281+36*i,405-i,2,3);
            Oval(0x0A0C0E,1176,383,16,24);
            Stroke(Rim,3, 1172,405, 1182,402, 1188,385, 1181,365, 1173,361);
            Fill(0x090A0C, 805,310, 862,321, 871,326, 1176,366, 1182,394,
                868,346, 854,348, 801,341);
            Fill(0x523020, 812,313, 863,323, 870,327, 1174,367, 1178,376, 864,332, 816,326);
            Stroke(0xFF8934,4, 803,311, 864,322, 871,325, 1173,366);
            Stroke(0xA44D25,3, 858,321, 864,333, 862,344);
            Stroke(Ink,4, 815,313, 819,324);
            Oval(0xF47A2C,803,326,11,16);
            Oval(0x090A0C,803,326,8,12);

            // Sloped glacis, fenders, fasteners, tow hooks and lamps.
            Fill(0x251A17, 988,502, 1091,447, 1331,426, 1418,442, 1522,460,
                1524,485, 1330,462, 1213,526, 1042,529);
            Fill(0xCE6023, 1040,525, 1097,445, 1327,428, 1298,466, 1212,519);
            Fill(0xF07226, 1064,515, 1151,465, 1258,459, 1206,512);
            Fill(Ink, 1093,465, 1097,447, 1199,439, 1171,462);
            Fill(Ink, 1174,457, 1180,440, 1327,430, 1312,451);
            Stroke(Light,3, 1063,478, 1096,444, 1329,427, 1412,439, 1527,454);
            Stroke(Ink,3, 1021,529, 1064,515, 1210,510, 1296,456, 1319,430);
            Stroke(Ink,3, 1094,514, 1154,466, 1252,457, 1197,510);
            Stroke(0xF68A3A,4, 1155,468, 1251,459);
            Stroke(0x814427,3, 1300,455, 1480,473, 1529,484);
            for (int i = 0; i < 3; i++)
            {
                int x = 1115+i*56;
                Stroke(0xA3572D,3, x,455-i*4, x+5,449-i*4, x+29,447-i*4);
                Stroke(Ink,3, x+13,444-i*4, x+18,436-i*4, x+38,435-i*4, x+40,443-i*4);
            }
            Fill(Ink, 954,512, 980,483, 1055,475, 1099,476, 1047,510,
                1026,520, 1012,532, 963,529);
            Fill(Light, 954,511, 983,482, 1035,480, 1013,508);
            Stroke(0xF99649,3, 966,500, 982,483, 1056,476, 1091,477);
            Fill(Ink, 1206,505, 1247,470, 1328,461, 1607,494, 1619,504, 1631,534,
                1612,534, 1599,515, 1317,480, 1294,508, 1290,519, 1233,519);
            Stroke(0x99522C,4, 1230,487, 1246,470, 1329,461, 1609,492, 1626,521);
            Fill(Light, 1223,499, 1250,472, 1316,466, 1292,494);
            Stroke(0xFFA451,3, 1230,493, 1250,472, 1312,467);
            for (int i = 0; i < 2; ++i)
            {
                int x = 1037 + i*174;
                int y = 536 - i*7;
                Oval(0xB95B29,x,y,8,13);
                Oval(Ink,x+1,y-1,6,10);
                Stroke(Rim,4, x,y-3, x+3,y-17, x+11,y-21);
            }
            Oval(Ink,1036,467,17,11);
            Oval(Light,1029,465,9,10);
            Oval(0x191718,1030,466,7,8);
            Oval(Ink,1209,490,12,16);
            Oval(0xAC5427,1208,488,8,11);
            Oval(0x41251C,1209,488,6,8);
            Stroke(0xF88A39,2, 1204,487, 1206,481, 1210,480);
        }

        private static int Crest(int x)
        {
            if (x < 870) return 756 - (x-630)*77/240;
            if (x < 1060) return 679 - (x-870)*31/190;
            if (x < 1410) return 648 - (x-1060)*20/350;
            return 628 - (x-1410)*49/250;
        }

        private void Bank()
        {
            Fill(Ink, 620,759, 745,711, 882,666, 1074,631, 1322,622,
                1433,616, 1660,566, 1660,760);
            Fill(0x894323, 695,746, 858,680, 900,673, 1039,638, 1233,622, 1410,619,
                1556,598, 1660,571, 1660,598, 1583,601, 1511,625, 1445,624,
                1393,647, 1325,638, 1278,664, 1243,649, 1168,658, 1085,688,
                1118,660, 1029,671, 979,662, 937,690, 890,681);
            Random r = new Random(514);
            for (int i = 0; i < 540; ++i)
            {
                int x = r.Next(639,1660);
                int y = Crest(x) + r.Next(-6,11);
                int color = i%5 == 0 ? 0xDC6429 : 0x984724;
                if (i%3 == 0) color = Ink;
                Fill(color, x-7,y+7, x+r.Next(-4,19),y-r.Next(5,28), x+2,y+6);
            }
            Fill(0x583122, 1020,753, 1064,700, 1154,663, 1123,698, 1078,724, 1062,754);
            Fill(0x46281F, 1381,754, 1455,717, 1500,661, 1593,627, 1513,689, 1472,737);
            Stroke(0x9B4F2F,3, 1026,753, 1069,700, 1155,662);
            Stroke(0x824127,3, 1455,720, 1500,660, 1561,638);
            Fill(0x1A1617, 1220,729, 1270,671, 1322,656, 1367,679, 1438,653, 1375,731);
            Stroke(0x74381E,4, 1291,673, 1318,664, 1351,682);
            for (int i = 0; i < 140; ++i)
            {
                int x = r.Next(823,1660);
                int y = r.Next(700,784);
                int color = i%3 == 0 ? 0x703723 : Ink;
                Fill(color, x,y, x+r.Next(3,48),y-r.Next(13,51), x+9,y);
            }
        }
    }
}
