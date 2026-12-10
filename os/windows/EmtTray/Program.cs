// Earth Metric Time tray clock. Started, and its --set path run elevated, on Windows Server 2025;
// the menu and dialog have not been exercised by a person (see ../STATUS.md).
//
//   EmtTray.exe                          run in the notification area
//   EmtTray.exe --set 2026@346.534       set the system clock (needs elevation; asks for nothing)
//   EmtTray.exe --set 534emt --dry-run   say exactly what would be set, change nothing
//
// The tray process never runs elevated. "Set clock..." starts a second, short-lived copy of
// this program with the "runas" verb, which is what raises the UAC prompt.

using System;
using System.ComponentModel;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Text;
using System.Globalization;
using System.Numerics;
using System.Runtime.InteropServices;
using System.Windows.Forms;
using Microsoft.Win32;

namespace EmtTray
{
    internal static class Native
    {
        [StructLayout(LayoutKind.Sequential)]
        internal struct SYSTEMTIME
        {
            public ushort wYear, wMonth, wDayOfWeek, wDay, wHour, wMinute, wSecond, wMilliseconds;
        }

        // SetSystemTime takes UTC and enables SeSystemtimePrivilege itself if the token holds it.
        [DllImport("kernel32.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        internal static extern bool SetSystemTime(ref SYSTEMTIME st);

        [DllImport("kernel32.dll")]
        [return: MarshalAs(UnmanagedType.Bool)]
        internal static extern bool AttachConsole(int processId);

        [DllImport("user32.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        internal static extern bool DestroyIcon(IntPtr handle);

        internal const int AttachParentProcess = -1;
        internal const int ErrorPrivilegeNotHeld = 1314;
        internal const int ErrorCancelled = 1223;
    }

    internal static class Program
    {
        internal const int ExitOk = 0, ExitUsage = 2, ExitBadStamp = 3, ExitPermission = 4, ExitFailed = 5;

        [STAThread]
        private static int Main(string[] args)
        {
            if (args.Length == 0)
            {
                ApplicationConfiguration.Initialize();
                using (var ctx = new TrayContext())
                {
                    // For automated checks, where nobody can look at the notification area:
                    // EMT_TRAY_DIAG names a file that gets one line once the icon exists.
                    string? diag = Environment.GetEnvironmentVariable("EMT_TRAY_DIAG");
                    if (!string.IsNullOrEmpty(diag))
                    {
                        try { System.IO.File.AppendAllText(diag, ctx.DiagnosticLine() + Environment.NewLine); }
                        catch (Exception e) when (e is System.IO.IOException || e is UnauthorizedAccessException) { }
                    }
                    Application.Run(ctx);
                }
                return ExitOk;
            }

            string? stamp = null;
            bool dryRun = false, quiet = false, help = false;
            for (int i = 0; i < args.Length; i++)
            {
                switch (args[i])
                {
                    case "--set" when i + 1 < args.Length: stamp = args[++i]; break;
                    case "--dry-run": dryRun = true; break;
                    case "--quiet": quiet = true; break;
                    default: help = true; break;
                }
            }
            Native.AttachConsole(Native.AttachParentProcess);   // a WinExe has no console of its own
            if (help || stamp == null)
            {
                Say("usage: EmtTray.exe [--set <stamp | time-alone> [--dry-run] [--quiet]]", quiet, MessageBoxIcon.Information);
                return ExitUsage;
            }
            return SetClock(stamp, dryRun, quiet);
        }

        private static void Say(string text, bool quiet, MessageBoxIcon icon)
        {
            try { Console.WriteLine(text); } catch (System.IO.IOException) { }
            if (!quiet) MessageBox.Show(text, "Earth Metric Time", MessageBoxButtons.OK, icon);
        }

        internal static int SetClock(string stamp, bool dryRun, bool quiet)
        {
            ClockPlan plan;
            try { plan = ClockPlan.Resolve(stamp, DateTimeOffset.UtcNow); }
            catch (Exception e) when (e is FormatException || e is ArgumentOutOfRangeException)
            {
                Say("emt: cannot set the clock: " + e.Message, quiet, MessageBoxIcon.Error);
                return ExitBadStamp;
            }
            if (dryRun)
            {
                Say("dry run, nothing changed: " + plan.Describe(), quiet, MessageBoxIcon.Information);
                return ExitOk;
            }
            var st = new Native.SYSTEMTIME
            {
                wYear = plan.GregorianYear, wMonth = plan.Month, wDayOfWeek = plan.DayOfWeek, wDay = plan.DayOfMonth,
                wHour = plan.Hour, wMinute = plan.Minute, wSecond = plan.Second, wMilliseconds = plan.Milliseconds,
            };
            if (Native.SetSystemTime(ref st))
            {
                Say("set: " + plan.Describe(), true, MessageBoxIcon.Information);
                return ExitOk;
            }
            int err = Marshal.GetLastWin32Error();
            if (err == Native.ErrorPrivilegeNotHeld)
            {
                Say("emt: permission denied: setting the clock needs an elevated (administrator) process. Nothing changed.", quiet, MessageBoxIcon.Error);
                return ExitPermission;
            }
            Say("emt: SetSystemTime failed: " + new Win32Exception(err).Message + " Nothing changed.", quiet, MessageBoxIcon.Error);
            return ExitFailed;
        }
    }

    internal sealed class TrayContext : ApplicationContext
    {
        private const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run";
        private const string RunValue = "EarthMetricTime";

        private readonly NotifyIcon icon = new NotifyIcon();
        private readonly System.Windows.Forms.Timer timer = new System.Windows.Forms.Timer();
        private readonly ToolStripMenuItem header = new ToolStripMenuItem { Enabled = false };
        private readonly ToolStripMenuItem words = new ToolStripMenuItem { Enabled = false };   // the 11th Thursday of Q4 2026
        private readonly ToolStripMenuItem p3 = new ToolStripMenuItem("3 digits (2026@346.534)");
        private readonly ToolStripMenuItem p5 = new ToolStripMenuItem("5 digits (2026@346.53412)");
        private readonly ToolStripMenuItem autostart = new ToolStripMenuItem("Start with Windows");
        private int precision = 3;
        private string shownMillidays = "";
        private IntPtr iconHandle = IntPtr.Zero;

        public TrayContext()
        {
            var menu = new ContextMenuStrip();
            menu.Items.Add(header);
            menu.Items.Add(words);
            menu.Items.Add(new ToolStripSeparator());
            menu.Items.Add("Copy stamp", null, (s, e) => Clipboard.SetText(EmtCore.FormatStamp(EmtCore.NowUnixNs(), precision)));
            menu.Items.Add("Copy time alone", null, (s, e) => Clipboard.SetText(EmtCore.FormatTime(EmtCore.NowUnixNs(), precision)));
            menu.Items.Add("Copy ISO 8601 and stamp", null, (s, e) =>
            {
                DateTimeOffset now = DateTimeOffset.UtcNow;
                Clipboard.SetText(now.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", CultureInfo.InvariantCulture) + " " + EmtCore.FormatStamp(EmtCore.ToUnixNs(now), precision));
            });
            var prec = new ToolStripMenuItem("Precision");
            p3.Click += (s, e) => SetPrecision(3);
            p5.Click += (s, e) => SetPrecision(5);
            prec.DropDownItems.Add(p3);
            prec.DropDownItems.Add(p5);
            menu.Items.Add(prec);
            menu.Items.Add(new ToolStripSeparator());
            menu.Items.Add("Set clock...", null, (s, e) => SetClockDialog());
            autostart.Click += (s, e) => ToggleAutostart();
            menu.Items.Add(autostart);
            menu.Items.Add(new ToolStripSeparator());
            menu.Items.Add("Exit", null, (s, e) => ExitThread());
            menu.Opening += (s, e) => { autostart.Checked = AutostartEnabled(); Tick(); };

            icon.ContextMenuStrip = menu;
            icon.Visible = true;
            icon.MouseClick += (s, e) =>
            {
                if (e.Button == MouseButtons.Left) Clipboard.SetText(EmtCore.FormatStamp(EmtCore.NowUnixNs(), precision));
            };
            SetPrecision(3);

            // A milliday is 86.4 s and the fifth digit turns every 0.864 s; 200 ms keeps the tooltip honest.
            timer.Interval = 200;
            timer.Tick += (s, e) => Tick();
            timer.Start();
            Tick();
        }

        internal string DiagnosticLine() =>
            "EmtTray up: icon visible=" + icon.Visible + " tooltip=\"" + icon.Text + "\" menu items=" + (icon.ContextMenuStrip?.Items.Count ?? 0);

        private void SetPrecision(int p)
        {
            precision = p;
            p3.Checked = p == 3;
            p5.Checked = p == 5;
        }

        private void Tick()
        {
            BigInteger now = EmtCore.NowUnixNs();
            EmtFields f = EmtCore.FromUnixNs(now);
            string stamp = EmtCore.FormatStamp(now, precision);
            // NotifyIcon.Text is limited to 127 characters; this is far below.
            // "2026@346.534  Thursday · week 50 · Q4": weeks and quarters counted from 1 (SPEC section 3a)
            string tip = stamp + "  " + EmtCore.Words(f.WeekYear, f.Day, "display");
            if (icon.Text != tip) icon.Text = tip;
            header.Text = stamp;
            words.Text = EmtCore.Words(f.WeekYear, f.Day, "quarter");
            string md = EmtCore.FormatClock(now, 3).Substring(1);
            if (md != shownMillidays)
            {
                shownMillidays = md;
                RenderIcon(md);
            }
        }

        // Draws the three milliday digits into the tray icon.
        private void RenderIcon(string digits)
        {
            int size = SystemInformation.SmallIconSize.Width >= 24 ? 32 : 16;
            using (var bmp = new Bitmap(size, size))
            {
                using (Graphics g = Graphics.FromImage(bmp))
                using (var font = new Font("Segoe UI", size * 0.52f, FontStyle.Bold, GraphicsUnit.Pixel))
                using (var brush = new SolidBrush(SystemColors.Window))
                using (var back = new SolidBrush(Color.FromArgb(255, 20, 60, 110)))
                using (var fmt = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center, FormatFlags = StringFormatFlags.NoWrap | StringFormatFlags.NoClip })
                {
                    g.TextRenderingHint = TextRenderingHint.AntiAliasGridFit;
                    g.FillRectangle(back, 0, 0, size, size);
                    g.DrawString(digits, font, brush, new RectangleF(-size, 0, size * 3, size), fmt);
                }
                IntPtr h = bmp.GetHicon();
                Icon old = icon.Icon!;
                IntPtr oldHandle = iconHandle;
                icon.Icon = Icon.FromHandle(h);
                iconHandle = h;
                old?.Dispose();
                if (oldHandle != IntPtr.Zero) Native.DestroyIcon(oldHandle);
            }
        }

        private void SetClockDialog()
        {
            using (var form = new Form())
            using (var box = new TextBox())
            using (var preview = new Label())
            using (var note = new Label())
            using (var ok = new Button())
            using (var cancel = new Button())
            {
                form.Text = "Set the system clock (Earth Metric Time)";
                form.FormBorderStyle = FormBorderStyle.FixedDialog;
                form.MaximizeBox = false;
                form.MinimizeBox = false;
                form.StartPosition = FormStartPosition.CenterScreen;
                form.ClientSize = new Size(460, 190);
                box.SetBounds(12, 12, 436, 24);
                box.Text = EmtCore.FormatStamp(EmtCore.NowUnixNs(), 5);
                preview.SetBounds(12, 44, 436, 40);
                note.SetBounds(12, 88, 436, 56);
                note.Text = "A stamp (2026@346.534) or a time alone (534emt = today). Windows will ask for administrator " +
                            "approval. If Windows time synchronisation is on, it will correct the clock again at its next sync.";
                ok.Text = "Set clock";
                ok.SetBounds(262, 152, 90, 28);
                ok.DialogResult = DialogResult.OK;
                cancel.Text = "Cancel";
                cancel.SetBounds(358, 152, 90, 28);
                cancel.DialogResult = DialogResult.Cancel;
                form.AcceptButton = ok;
                form.CancelButton = cancel;
                form.Controls.AddRange(new Control[] { box, preview, note, ok, cancel });

                void Refresh()
                {
                    try
                    {
                        ClockPlan plan = ClockPlan.Resolve(box.Text, DateTimeOffset.UtcNow);
                        preview.Text = plan.Stamp + "\n= " + plan.Utc.ToString("yyyy-MM-dd HH:mm:ss.fff 'UTC'", CultureInfo.InvariantCulture) +
                                       "  (local " + plan.Utc.ToLocalTime().ToString("yyyy-MM-dd HH:mm:ss", CultureInfo.InvariantCulture) + ")";
                        ok.Enabled = true;
                    }
                    catch (Exception e) when (e is FormatException || e is ArgumentOutOfRangeException)
                    {
                        preview.Text = e.Message;
                        ok.Enabled = false;
                    }
                }
                box.TextChanged += (s, e) => Refresh();
                Refresh();

                if (form.ShowDialog() != DialogResult.OK) return;
                RunElevated(box.Text);
            }
        }

        private void RunElevated(string stamp)
        {
            // The stamp has already been validated by ClockPlan.Resolve: it contains only [0-9@.a-zA-Z -],
            // so quoting it is enough.
            var psi = new ProcessStartInfo
            {
                FileName = Environment.ProcessPath ?? Application.ExecutablePath,
                Arguments = "--set \"" + stamp + "\" --quiet",
                Verb = "runas",              // raises the UAC prompt
                UseShellExecute = true,
            };
            try
            {
                using (Process? p = Process.Start(psi))
                {
                    if (p == null) return;
                    p.WaitForExit();
                    if (p.ExitCode == Program.ExitOk)
                        icon.ShowBalloonTip(4000, "Earth Metric Time", "System clock set to " + stamp + ".", ToolTipIcon.Info);
                    else
                        icon.ShowBalloonTip(6000, "Earth Metric Time", "The clock was not changed (exit code " + p.ExitCode.ToString(CultureInfo.InvariantCulture) + ").", ToolTipIcon.Error);
                }
            }
            catch (Win32Exception e) when (e.NativeErrorCode == Native.ErrorCancelled)
            {
                icon.ShowBalloonTip(4000, "Earth Metric Time", "Cancelled at the administrator prompt. The clock was not changed.", ToolTipIcon.Info);
            }
            shownMillidays = "";
            Tick();
        }

        private static bool AutostartEnabled()
        {
            using (RegistryKey? k = Registry.CurrentUser.OpenSubKey(RunKey, false))
                return k?.GetValue(RunValue) != null;
        }

        // Per-user only (HKCU), no elevation. Undo: untick the menu item, or delete the value.
        private static void ToggleAutostart()
        {
            using (RegistryKey k = Registry.CurrentUser.CreateSubKey(RunKey))
            {
                if (k.GetValue(RunValue) != null) k.DeleteValue(RunValue, false);
                else k.SetValue(RunValue, "\"" + (Environment.ProcessPath ?? Application.ExecutablePath) + "\"");
            }
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing)
            {
                timer.Dispose();
                icon.Visible = false;
                icon.Dispose();
                if (iconHandle != IntPtr.Zero) { Native.DestroyIcon(iconHandle); iconHandle = IntPtr.Zero; }
            }
            base.Dispose(disposing);
        }
    }
}
