using System;
using System.Diagnostics;
using System.IO;
using System.Management;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Security.Principal;
using System.Threading;
using System.Windows.Forms;
using Microsoft.Win32;

[assembly: AssemblyTitle("EdgeLauncher Setup")]
[assembly: AssemblyProduct("EdgeLauncher")]
[assembly: AssemblyDescription("EdgeLauncher installer for Windows")]
[assembly: AssemblyVersion("1.5.0.0")]
[assembly: AssemblyFileVersion("1.5.0.0")]
[assembly: AssemblyInformationalVersion("1.5.0")]

internal static class Installer
{
    private static readonly string Root = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "EdgeLauncher");
    private static readonly string AppDirectory = Path.Combine(Root, "Startup");
    private static readonly string LauncherPath = Path.Combine(AppDirectory, "EdgeLauncher.exe");
    private static readonly string ScriptPath = Path.Combine(AppDirectory, "EdgeLauncher.ps1");
    private static readonly string SetupPath = Path.Combine(AppDirectory, "EdgeLauncherSetup.exe");
    private static readonly string MenuShortcut = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Programs), "EdgeLauncher.lnk");
    private static readonly string StartupShortcut = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Startup), "EdgeLauncher.lnk");
    private const string UninstallKey = @"Software\Microsoft\Windows\CurrentVersion\Uninstall\EdgeLauncher";
    private const string FrameworkHash = "304659962D5F69CE9E649F28282FCC24F8098DDB032CB6FB3D1FB1FB0B58A85B";
    private static readonly string Sid = WindowsIdentity.GetCurrent().User.Value;
    private static bool silent;

    [STAThread]
    private static int Main(string[] args)
    {
        Application.EnableVisualStyles();
        silent = Array.IndexOf(args, "--silent") >= 0;
        bool uninstall = Array.IndexOf(args, "--uninstall") >= 0;
        bool worker = Array.IndexOf(args, "--uninstall-worker") >= 0;
        try
        {
            if (worker)
            {
                int index = Array.IndexOf(args, "--uninstall-worker");
                int parentId = Int32.Parse(args[index + 1]);
                try { using (Process parent = Process.GetProcessById(parentId)) parent.WaitForExit(15000); }
                catch (ArgumentException) { }
                Uninstall();
                Notify("EdgeLauncher удалён. Настройки и список ярлыков сохранены.");
                return 0;
            }
            if (uninstall)
            {
                if (!silent && MessageBox.Show("Удалить EdgeLauncher? Настройки и ярлыки внутри панели сохранятся.", "EdgeLauncher", MessageBoxButtons.YesNo, MessageBoxIcon.Question) != DialogResult.Yes) return 0;
                string copy = Path.Combine(Path.GetTempPath(), "EdgeLauncher-uninstall-" + Guid.NewGuid().ToString("N") + ".exe");
                File.Copy(Assembly.GetExecutingAssembly().Location, copy);
                Process.Start(new ProcessStartInfo(copy, "--uninstall-worker " + Process.GetCurrentProcess().Id + (silent ? " --silent" : "")) { UseShellExecute = false, CreateNoWindow = true });
                return 0;
            }
            Install(Array.IndexOf(args, "--no-launch") < 0);
            return 0;
        }
        catch (Exception error)
        {
            if (silent) Console.Error.WriteLine(error.Message);
            else MessageBox.Show(error.Message, "EdgeLauncher — установка", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
    }

    private static void Install(bool launch)
    {
        if (Environment.OSVersion.Version.Major < 10 || Environment.OSVersion.Version.Build < 14393)
            throw new InvalidOperationException("Для EdgeLauncher необходима Windows 10 версии 1607 или новее либо Windows 11.");
        using (Mutex setup = new Mutex(false, "Local\\EdgeLauncher.Setup." + Sid))
        {
            if (!Acquire(setup, 0)) throw new InvalidOperationException("Установка EdgeLauncher уже выполняется.");
            try
            {
                bool reboot = EnsureFramework();
                if (!reboot) VerifyPowerShell();
                using (Mutex app = LockApplication())
                {
                    try
                    {
                        Directory.CreateDirectory(AppDirectory);
                        InstallFiles();
                        CreateShortcut(MenuShortcut, LauncherPath);
                        RegisterUninstaller();
                        RefreshShellIcon(LauncherPath);
                        RefreshShellIcon(MenuShortcut);
                    }
                    finally { app.ReleaseMutex(); }
                }
                if (reboot)
                {
                    Notify("EdgeLauncher установлен. Перезагрузи компьютер для завершения установки .NET Framework.");
                    return;
                }
                if (launch) Process.Start(new ProcessStartInfo(LauncherPath) { WorkingDirectory = AppDirectory, UseShellExecute = false, CreateNoWindow = true });
                Notify("EdgeLauncher установлен. Найди его в меню Пуск или подведи мышь к краю экрана.");
            }
            finally { setup.ReleaseMutex(); }
        }
    }

    private static bool Acquire(Mutex mutex, int timeout)
    {
        try { return mutex.WaitOne(timeout); }
        catch (AbandonedMutexException) { return true; }
    }

    private static bool FrameworkReady()
    {
        RegistryView view = Environment.Is64BitOperatingSystem ? RegistryView.Registry64 : RegistryView.Registry32;
        using (RegistryKey machine = RegistryKey.OpenBaseKey(RegistryHive.LocalMachine, view))
        using (RegistryKey framework = machine.OpenSubKey(@"SOFTWARE\Microsoft\NET Framework Setup\NDP\v4\Full"))
        {
            return framework != null && Convert.ToInt32(framework.GetValue("Release", 0)) >= 528040;
        }
    }

    private static bool EnsureFramework()
    {
        if (FrameworkReady()) return false;
        string path = Path.Combine(Path.GetTempPath(), "EdgeLauncher-dotnet-" + Guid.NewGuid().ToString("N") + ".exe");
        try
        {
            Extract("DotNet48.exe", path);
            using (SHA256 sha = SHA256.Create())
            using (FileStream stream = File.OpenRead(path))
                if (BitConverter.ToString(sha.ComputeHash(stream)).Replace("-", "") != FrameworkHash)
                    throw new InvalidDataException("Проверка установщика .NET Framework не пройдена.");
            ProcessStartInfo info = new ProcessStartInfo(path, (silent ? "/q" : "/passive") + " /norestart /ChainingPackage EdgeLauncher") { UseShellExecute = true, Verb = "runas" };
            using (Process process = Process.Start(info))
            {
                process.WaitForExit();
                if (process.ExitCode == 3010 || process.ExitCode == 1641) return true;
                if (process.ExitCode != 0 || !FrameworkReady())
                    throw new InvalidOperationException("Не удалось установить .NET Framework 4.8. Код: " + process.ExitCode + ". Проверь подключение к интернету и повтори установку.");
            }
            return false;
        }
        finally { File.Delete(path); }
    }

    private static void VerifyPowerShell()
    {
        string path = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");
        if (!File.Exists(path)) throw new InvalidOperationException("В Windows отсутствует системный Windows PowerShell. Восстанови компоненты Windows и повтори установку.");
        string arguments = "-NoProfile -NonInteractive -STA -Command \"$ErrorActionPreference='Stop'; if ($PSVersionTable.PSVersion -lt [version]'5.1') { exit 2 }; Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase,System.Windows.Forms,System.Drawing,System.Web.Extensions; exit 0\"";
        using (Process probe = Process.Start(new ProcessStartInfo(path, arguments) { UseShellExecute = false, CreateNoWindow = true }))
        {
            if (!probe.WaitForExit(30000)) { probe.Kill(); throw new InvalidOperationException("Проверка Windows PowerShell не завершилась. Повтори установку."); }
            if (probe.ExitCode != 0) throw new InvalidOperationException("Системные компоненты Windows PowerShell или WPF недоступны. Восстанови Windows и повтори установку.");
        }
    }

    private static Mutex LockApplication()
    {
        Mutex app = new Mutex(false, "Local\\EdgeLauncher." + Sid);
        if (Acquire(app, 0)) return app;
        try
        {
            StopInstalledLauncher();
            if (Acquire(app, 5000)) return app;
            throw new InvalidOperationException("EdgeLauncher запущен из другой папки. Закрой панель через кнопку «Выход» и повтори установку.");
        }
        catch { app.Dispose(); throw; }
    }

    private static void StopInstalledLauncher()
    {
        int session = Process.GetCurrentProcess().SessionId;
        using (ManagementObjectSearcher search = new ManagementObjectSearcher("SELECT ProcessId, CommandLine FROM Win32_Process WHERE Name='powershell.exe' AND SessionId=" + session))
        using (ManagementObjectCollection results = search.Get())
        {
            foreach (ManagementObject entry in results)
            using (entry)
            {
                string command = entry["CommandLine"] as string;
                if (String.IsNullOrEmpty(command) || !RunsInstalledScript(command)) continue;
                try
                {
                    using (Process process = Process.GetProcessById(Convert.ToInt32(entry["ProcessId"])))
                    {
                        if (process.CloseMainWindow() && process.WaitForExit(2000)) continue;
                        if (!process.HasExited) { process.Kill(); process.WaitForExit(5000); }
                    }
                }
                catch (ArgumentException) { }
            }
        }
    }

    [DllImport("shell32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    private static extern IntPtr CommandLineToArgvW(string commandLine, out int count);
    [DllImport("kernel32.dll")]
    private static extern IntPtr LocalFree(IntPtr pointer);

    private static bool RunsInstalledScript(string command)
    {
        int count;
        IntPtr args = CommandLineToArgvW(command, out count);
        if (args == IntPtr.Zero) return false;
        try
        {
            for (int i = 0; i + 1 < count; i++)
                if (String.Equals(Marshal.PtrToStringUni(Marshal.ReadIntPtr(args, i * IntPtr.Size)), "-File", StringComparison.OrdinalIgnoreCase))
                    return String.Equals(Marshal.PtrToStringUni(Marshal.ReadIntPtr(args, (i + 1) * IntPtr.Size)), ScriptPath, StringComparison.OrdinalIgnoreCase);
            return false;
        }
        finally { LocalFree(args); }
    }

    private static void Extract(string resource, string path)
    {
        using (Stream input = Assembly.GetExecutingAssembly().GetManifestResourceStream(resource))
        {
            if (input == null) throw new InvalidDataException("В установщике отсутствует файл " + resource);
            using (FileStream output = new FileStream(path, FileMode.CreateNew, FileAccess.Write)) input.CopyTo(output);
        }
    }

    private static void InstallFiles()
    {
        string[] paths = { LauncherPath, ScriptPath, SetupPath };
        string[] resources = { "EdgeLauncher.exe", "EdgeLauncher.ps1" };
        string suffix = "." + Guid.NewGuid().ToString("N");
        bool[] replaced = new bool[paths.Length];
        bool installingFromExistingSetup = String.Equals(Assembly.GetExecutingAssembly().Location, SetupPath, StringComparison.OrdinalIgnoreCase);
        bool[] existed = new bool[paths.Length];
        int completed = 0;
        bool finished = false;
        try
        {
            for (int i = 0; i < resources.Length; i++) Extract(resources[i], paths[i] + suffix + ".new");
            if (!installingFromExistingSetup) File.Copy(Assembly.GetExecutingAssembly().Location, SetupPath + suffix + ".new");
            for (int i = 0; i < paths.Length; i++)
            {
                if (i == 2 && installingFromExistingSetup) break;
                existed[i] = File.Exists(paths[i]);
                if (existed[i]) File.Replace(paths[i] + suffix + ".new", paths[i], paths[i] + suffix + ".bak");
                else File.Move(paths[i] + suffix + ".new", paths[i]);
                replaced[i] = true;
                completed++;
            }
            finished = true;
        }
        catch
        {
            for (int i = completed - 1; i >= 0; i--)
            {
                if (!replaced[i]) continue;
                if (existed[i]) File.Replace(paths[i] + suffix + ".bak", paths[i], null);
                else File.Delete(paths[i]);
            }
            finished = true;
            throw;
        }
        finally
        {
            foreach (string path in paths)
            {
                File.Delete(path + suffix + ".new");
                if (finished) File.Delete(path + suffix + ".bak");
            }
        }
    }

    private static dynamic Shortcut(string path)
    {
        dynamic shell = Activator.CreateInstance(Type.GetTypeFromProgID("WScript.Shell"));
        return shell.CreateShortcut(path);
    }

    private static void CreateShortcut(string path, string target)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(path));
        dynamic shortcut = Shortcut(path);
        shortcut.TargetPath = target;
        shortcut.WorkingDirectory = AppDirectory;
        shortcut.Description = "EdgeLauncher";
        shortcut.IconLocation = target + ",0";
        shortcut.Save();
    }

    [DllImport("shell32.dll", CharSet = CharSet.Unicode)]
    private static extern void SHChangeNotify(uint eventId, uint flags, string item, IntPtr reserved);

    private static void RefreshShellIcon(string path)
    {
        SHChangeNotify(0x00002000, 0x0005, path, IntPtr.Zero);
    }

    private static void RemoveShortcut(string path)
    {
        if (!File.Exists(path)) return;
        dynamic shortcut = Shortcut(path);
        if (String.Equals((string)shortcut.TargetPath, LauncherPath, StringComparison.OrdinalIgnoreCase)) File.Delete(path);
    }

    private static void RegisterUninstaller()
    {
        using (RegistryKey key = Registry.CurrentUser.CreateSubKey(UninstallKey))
        {
            key.SetValue("DisplayName", "EdgeLauncher");
            key.SetValue("DisplayVersion", FileVersionInfo.GetVersionInfo(LauncherPath).ProductVersion);
            key.SetValue("InstallLocation", AppDirectory);
            key.SetValue("DisplayIcon", LauncherPath);
            key.SetValue("UninstallString", "\"" + SetupPath + "\" --uninstall");
            key.SetValue("QuietUninstallString", "\"" + SetupPath + "\" --uninstall --silent");
            key.SetValue("NoModify", 1, RegistryValueKind.DWord);
            key.SetValue("NoRepair", 1, RegistryValueKind.DWord);
        }
    }

    private static void Uninstall()
    {
        using (Mutex setup = new Mutex(false, "Local\\EdgeLauncher.Setup." + Sid))
        {
            if (!Acquire(setup, 0)) throw new InvalidOperationException("Установка EdgeLauncher уже выполняется.");
            try
            {
                using (Mutex app = LockApplication())
                {
                    try
                    {
                        RemoveShortcut(MenuShortcut);
                        RemoveShortcut(StartupShortcut);
                        File.Delete(LauncherPath);
                        File.Delete(ScriptPath);
                        File.Delete(SetupPath);
                        if (Directory.Exists(AppDirectory) && Directory.GetFileSystemEntries(AppDirectory).Length == 0) Directory.Delete(AppDirectory);
                        Registry.CurrentUser.DeleteSubKeyTree(UninstallKey, false);
                    }
                    finally { app.ReleaseMutex(); }
                }
            }
            finally { setup.ReleaseMutex(); }
        }
    }

    private static void Notify(string message)
    {
        if (!silent) MessageBox.Show(message, "EdgeLauncher", MessageBoxButtons.OK, MessageBoxIcon.Information);
    }
}