using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Windows.Forms;

[assembly: AssemblyTitle("EdgeLauncher")]
[assembly: AssemblyProduct("EdgeLauncher")]
[assembly: AssemblyDescription("EdgeLauncher for Windows")]
[assembly: AssemblyVersion("1.4.1.0")]
[assembly: AssemblyFileVersion("1.4.1.0")]
[assembly: AssemblyInformationalVersion("1.4.1")]

internal static class Launcher
{
    [STAThread]
    private static int Main()
    {
        try
        {
            string directory = AppDomain.CurrentDomain.BaseDirectory;
            string script = Path.Combine(directory, "EdgeLauncher.ps1");
            if (!File.Exists(script))
            {
                MessageBox.Show(
                    "Распакуй весь архив EdgeLauncher в одну папку и снова запусти EdgeLauncher.exe.",
                    "EdgeLauncher", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return 1;
            }

            string powershell = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");
            var startInfo = new ProcessStartInfo
            {
                FileName = powershell,
                Arguments = "-NoProfile -STA -ExecutionPolicy Bypass -File \"" + script + "\"",
                WorkingDirectory = directory,
                UseShellExecute = false,
                CreateNoWindow = true
            };
            using (Process process = Process.Start(startInfo)) { }
            return 0;
        }
        catch (Exception error)
        {
            MessageBox.Show("Не удалось запустить панель. " + error.Message,
                "EdgeLauncher", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
    }
}
