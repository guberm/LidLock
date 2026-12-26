using System;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;

namespace LidLock
{
    internal static class Program
    {
        internal static string LogPath;

        internal static void Log(string s)
        {
            try
            {
                string dir = Path.GetDirectoryName(LogPath);
                if (!Directory.Exists(dir)) Directory.CreateDirectory(dir);
                FileInfo fi = new FileInfo(LogPath);
                if (fi.Exists && fi.Length > 512 * 1024)
                {
                    string old = LogPath + ".old";
                    if (File.Exists(old)) File.Delete(old);
                    File.Move(LogPath, old);
                }
                File.AppendAllText(LogPath, DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss.fff") + " " + s + Environment.NewLine);
            }
            catch { }
        }

        [STAThread]
        static void Main()
        {
            bool created;
            using (Mutex mutex = new Mutex(true, "Global\\LidLockWatcher", out created))
            {
                if (!created) return;
                LogPath = Path.Combine(
                    Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                    "LidLock", "lidlock.log");
                Application.EnableVisualStyles();
                Application.SetCompatibleTextRenderingDefault(false);
                Application.Run(new LidForm());
            }
        }
    }

    internal class LidForm : Form
    {
        [StructLayout(LayoutKind.Sequential)]
        private struct POWERBROADCAST_SETTING
        {
            public Guid PowerSetting;
            public uint DataLength;
            public byte Data;
        }

        [DllImport("user32.dll", SetLastError = true)]
        private static extern IntPtr RegisterPowerSettingNotification(IntPtr hRecipient, ref Guid PowerSettingGuid, uint Flags);

        [DllImport("user32.dll", SetLastError = true)]
        private static extern bool UnregisterPowerSettingNotification(IntPtr handle);

        [DllImport("user32.dll", SetLastError = true)]
        private static extern bool LockWorkStation();

        private static readonly Guid GUID_LIDSWITCH_STATE_CHANGE = new Guid("ba3e0f4d-b817-4094-a2d1-d56379e6a0f3");
        private static readonly Guid GUID_CONSOLE_DISPLAY_STATE = new Guid("6fe69556-704a-47a0-8f24-c28d936fda47");

        private const int WM_POWERBROADCAST = 0x0218;
        private const int PBT_POWERSETTINGCHANGE = 0x8013;
        private const uint DEVICE_NOTIFY_WINDOW_HANDLE = 0;

        private IntPtr regLid = IntPtr.Zero;
        private IntPtr regDisplay = IntPtr.Zero;
        private int lastLid = -1;
        private int lastDisplay = -1;

        public LidForm()
        {
            FormBorderStyle = FormBorderStyle.None;
            ShowInTaskbar = false;
            StartPosition = FormStartPosition.Manual;
            Location = new System.Drawing.Point(-32000, -32000);
            Size = new System.Drawing.Size(1, 1);
            Load += OnLoad;
            FormClosing += delegate
            {
                try
                {
                    if (regLid != IntPtr.Zero) UnregisterPowerSettingNotification(regLid);
                    if (regDisplay != IntPtr.Zero) UnregisterPowerSettingNotification(regDisplay);
                }
                catch { }
            };
        }

        private void OnLoad(object sender, EventArgs e)
        {
            Guid g1 = GUID_LIDSWITCH_STATE_CHANGE;
            regLid = RegisterPowerSettingNotification(this.Handle, ref g1, DEVICE_NOTIFY_WINDOW_HANDLE);
            int err1 = Marshal.GetLastWin32Error();
            Guid g2 = GUID_CONSOLE_DISPLAY_STATE;
            regDisplay = RegisterPowerSettingNotification(this.Handle, ref g2, DEVICE_NOTIFY_WINDOW_HANDLE);
            int err2 = Marshal.GetLastWin32Error();
            Program.Log("started pid=" + Process.GetCurrentProcess().Id
                + " regLid=" + regLid.ToInt64() + " err=" + err1
                + " regDisplay=" + regDisplay.ToInt64() + " err=" + err2);
        }

        protected override void WndProc(ref Message m)
        {
            if (m.Msg == WM_POWERBROADCAST && m.WParam.ToInt64() == PBT_POWERSETTINGCHANGE && m.LParam != IntPtr.Zero)
            {
                try
                {
                    POWERBROADCAST_SETTING pbs = (POWERBROADCAST_SETTING)Marshal.PtrToStructure(m.LParam, typeof(POWERBROADCAST_SETTING));
                    int val = pbs.Data;
                    if (pbs.PowerSetting == GUID_LIDSWITCH_STATE_CHANGE)
                    {
                        lastLid = val;
                        Program.Log("lid state=" + (val == 0 ? "CLOSED" : "OPEN") + " raw=" + val);
                        if (val == 0) DoLock("lid-closed");
                    }
                    else if (pbs.PowerSetting == GUID_CONSOLE_DISPLAY_STATE)
                    {
                        int prev = lastDisplay;
                        lastDisplay = val;
                        Program.Log("display state=" + val + " prev=" + prev);
                        if (val == 0 && prev != 0) DoLock("display-off");
                    }
                }
                catch (Exception ex)
                {
                    Program.Log("wndproc error " + ex.Message);
                }
            }
            base.WndProc(ref m);
        }

        private void DoLock(string why)
        {
            bool ok = LockWorkStation();
            Program.Log("LockWorkStation(" + why + ") ok=" + ok);
        }
    }
}
