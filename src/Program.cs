using System;
using System.IO;
using System.Reflection;
using System.Security.Principal;
using System.Threading;
using System.Windows;
using Forms = System.Windows.Forms;

[assembly: AssemblyTitle("盖 · 桌面猫")]
[assembly: AssemblyDescription("银虎斑猫的 Windows 桌面小屋")]
[assembly: AssemblyProduct("盖")]
[assembly: AssemblyVersion("1.0.1.0")]
[assembly: AssemblyFileVersion("1.0.1.0")]
[assembly: AssemblyInformationalVersion("1.0.1")]

namespace Mistpaw
{
    internal static class Program
    {
        [STAThread]
        private static int Main()
        {
            string account = WindowsIdentity.GetCurrent().User.Value;
            string prefix = @"Local\Mistpaw." + account;
            bool first;
            using (var recall = new EventWaitHandle(false, EventResetMode.AutoReset, prefix + ".Recall"))
            using (var mutex = new Mutex(true, prefix + ".Instance", out first))
            {
                if (!first) { recall.Set(); return 0; }
                try
                {
                    Forms.Application.EnableVisualStyles();
                    var app = new Application { ShutdownMode = ShutdownMode.OnExplicitShutdown };
                    var path = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Mistpaw");
                    using (var host = new DesktopApp(app, path))
                    {
                        var subscription = ThreadPool.RegisterWaitForSingleObject(recall, delegate(object target, bool expired)
                        {
                            if (!app.Dispatcher.HasShutdownStarted)
                                app.Dispatcher.BeginInvoke(new Action(host.Recall));
                        }, null, Timeout.Infinite, false);
                        try { return app.Run(); }
                        finally { subscription.Unregister(null); }
                    }
                }
                catch (Exception error)
                {
                    MessageBox.Show(error.GetBaseException().Message, "盖 · 运行提示", MessageBoxButton.OK, MessageBoxImage.Error);
                    return 1;
                }
                finally { mutex.ReleaseMutex(); }
            }
        }
    }
}
