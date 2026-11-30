using System;
using System.ComponentModel;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Threading;
using System.Windows;
using System.Windows.Threading;
using Forms = System.Windows.Forms;

namespace Mistpaw
{
    internal sealed class DesktopApp : IDisposable
    {
        private readonly Application app;
        private readonly StateStore store;
        private readonly CatState state;
        private readonly string directory;
        private readonly PetWindow cat;
        private readonly Forms.NotifyIcon tray;
        private readonly Forms.ContextMenuStrip menu;
        private readonly Icon icon;
        private readonly Font menuFont;
        private readonly PetSounds sounds = new PetSounds();
        private readonly DispatcherTimer clock = new DispatcherTimer();
        private readonly Stopwatch focus = new Stopwatch();
        private TimeSpan focusLength;
        private SettingsWindow settings;
        private bool clickThrough;
        private bool saveProblem;
        private bool dirty;
        private bool exiting;
        private Forms.ToolStripMenuItem title, sleep, focusItem, pass, visibility;
        private readonly Forms.ToolStripItem[] catActions, drivingActions;

        public DesktopApp(Application application, string dataDirectory)
        {
            app = application;
            directory = dataDirectory;
            store = new StateStore(dataDirectory);
            bool recovered, migrated;
            state = store.Load(out recovered, out migrated);
            cat = new PetWindow(state.Options);
            app.MainWindow = cat;
            cat.Command += Do;
            cat.MenuRequested += ShowMenu;
            menu = new Forms.ContextMenuStrip();
            menuFont = new Font("Microsoft YaHei UI", 10);
            menu.Font = menuFont;
            menu.ShowImageMargin = false;
            menu.ShowCheckMargin = true;
            menu.BackColor = Color.FromArgb(250, 249, 242);
            menu.ForeColor = Color.FromArgb(29, 58, 49);
            title = Item(PetOptions.DefaultName, null);
            menu.Items.Add(new Forms.ToolStripSeparator());
            catActions = new Forms.ToolStripItem[] {
                Item("摸摸头", "pet"), Item("喂小鱼", "feed"), Item("丢毛线球", "yarn"), Item("追逐光标", "chase"),
                Item("纸箱捉迷藏", "boxes"), sleep = Item("睡一会儿", "sleep-toggle")
            };
            drivingActions = new Forms.ToolStripItem[] {
                Item("闪灯招呼", "flash"), Item("环屏兜风", "cruise"), Item("倒车入位", "reverse"), Item("停车休息", "park")
            };
            menu.Items.Add(new Forms.ToolStripSeparator());
            focusItem = Item("专注陪伴", "focus");
            Item("猫咪小屋 · 设置", "settings"); Item("使用手册", "guide");
            menu.Items.Add(new Forms.ToolStripSeparator());
            pass = Item("鼠标穿透", "pass");
            visibility = Item("隐藏", "visibility");
            Item("召回到主屏", "home"); Item("退出", "exit");
            menu.Opening += delegate { UpdateMenu(); };
            using (var stream = Art.Resource("cat.ico"))
            using (var original = new Icon(stream, 32, 32)) icon = (Icon)original.Clone();
            tray = new Forms.NotifyIcon { Icon = icon, ContextMenuStrip = menu, Text = TrayTitle(), Visible = true };
            tray.MouseDoubleClick += delegate(object sender, Forms.MouseEventArgs e)
            {
                if (e.Button == Forms.MouseButtons.Left) Recall();
            };
            cat.Closed += delegate { if (!exiting) app.Shutdown(); };
            clock.Interval = TimeSpan.FromMilliseconds(500);
            clock.Tick += delegate { Tick(); };
            cat.Show();
            cat.Rehome();
            cat.Tell(state.Options.Driving ? "单击闪灯，双击兜风" : "单击摸摸头，右键找玩具");
            if (recovered) Notify("已恢复猫咪小屋", "存档读取异常，已使用可用的备份或默认设置。");
            if (migrated) Save();
        }

        private Forms.ToolStripMenuItem Item(string label, string action)
        {
            var item = new Forms.ToolStripMenuItem(label) { Enabled = action != null };
            if (action != null) item.Click += delegate { Do(action); };
            menu.Items.Add(item);
            return item;
        }
        private string TrayTitle()
        {
            if (state.Options.Name == PetOptions.DefaultName) return "盖 · 桌面猫";
            string title = state.Options.Name + " · 盖桌宠";
            // The Windows notification-area API allows at most 63 UTF-16 code units.
            return title.Length <= 63 ? title : "盖 · 桌面猫";
        }
        private string Remaining()
        {
            var left = TimeSpan.FromSeconds(Math.Max(0, Math.Ceiling((focusLength - focus.Elapsed).TotalSeconds)));
            return String.Format("{0:00}:{1:00}", (int)left.TotalMinutes, left.Seconds);
        }
        private void UpdateMenu()
        {
            title.Text = state.Options.Name.Replace("&", "&&") + "   ·   桌面猫";
            foreach (var item in catActions) item.Available = !state.Options.Driving;
            foreach (var item in drivingActions) item.Available = state.Options.Driving;
            sleep.Text = cat.IsSleeping ? "叫醒它" : "睡一会儿";
            pass.Checked = clickThrough;
            visibility.Text = cat.IsVisible ? "隐藏" : "显示";
            focusItem.Text = focus.IsRunning ? "结束专注   " + Remaining() : "专注陪伴   " + state.Options.FocusMinutes + " 分钟";
        }
        private void ShowMenu()
        {
            menu.Show(Forms.Cursor.Position);
        }
        public void Recall()
        {
            if (exiting) return;
            clickThrough = false;
            cat.SetClickThrough(false);
            if (!cat.IsVisible) cat.Show();
            cat.Rehome();
            cat.Tell("我在这里。");
        }
        private void ShowCat()
        {
            if (!cat.IsVisible) cat.Show();
        }
        private void Do(string action)
        {
            switch (action)
            {
                case "pet": case "feed": case "yarn": case "chase": case "boxes":
                    if (state.Options.Driving) return;
                    ShowCat();
                    StopFocus(false);
                    if (action == "boxes" && clickThrough)
                    {
                        clickThrough = false;
                        cat.SetClickThrough(false);
                    }
                    cat.Act(action);
                    Record(action);
                    Play(action);
                    break;
                case "sleep-toggle":
                    if (state.Options.Driving) return;
                    ShowCat();
                    StopFocus(false);
                    cat.Act(cat.IsSleeping ? "wake" : "sleep");
                    break;
                case "flash": case "cruise": case "reverse": case "park":
                    if (!state.Options.Driving) return;
                    ShowCat();
                    if (action == "cruise" || action == "reverse")
                    {
                        StopFocus(false);
                        Record(action);
                    }
                    cat.Act(action);
                    break;
                case "focus":
                    if (focus.IsRunning) StopFocus(false);
                    else
                    {
                        ShowCat();
                        focusLength = TimeSpan.FromMinutes(state.Options.FocusMinutes);
                        focus.Restart();
                        cat.SetFocus(true);
                        cat.Tell((state.Options.Driving ? "停在这里陪你 " : "陪你坐 ") + state.Options.FocusMinutes + " 分钟。");
                        clock.Start();
                        Tick();
                    }
                    break;
                case "pass":
                    clickThrough = !clickThrough;
                    cat.SetClickThrough(clickThrough);
                    if (clickThrough) cat.Tell("双击托盘猫咪就能召回我");
                    break;
                case "visibility": if (cat.IsVisible) cat.Hide(); else cat.Show(); break;
                case "home": Recall(); break;
                case "guide": OpenGuide(); break;
                case "settings": OpenSettings(); break;
                case "exit": app.Shutdown(); break;
            }
        }
        private void Tick()
        {
            if (!focus.IsRunning) return;
            if (focus.Elapsed >= focusLength) { StopFocus(true); return; }
            tray.Text = "专注 " + Remaining() + " · 盖";
            if (menu.Visible) UpdateMenu();
        }
        private void StopFocus(bool completed)
        {
            if (!focus.IsRunning) return;
            clock.Stop();
            focus.Reset();
            cat.SetFocus(false);
            tray.Text = TrayTitle();
            if (completed)
            {
                Record("focus-complete");
                cat.Tell("时间到啦，一起伸个懒腰。");
                Notify(state.Options.Name + " 提醒你", "这段专注完成了，起来伸个懒腰吧。");
                Play("focus-complete");
            }
            else cat.Tell("好，休息一下。");
        }
        private void Record(string action)
        {
            state.Journal.Record(action, DateTime.UtcNow);
            Save();
            if (settings != null) settings.RefreshJournal(state.Journal);
        }
        private void Play(string action)
        {
            if (!state.Options.Sound) return;
            try { sounds.Play(action); }
            catch (InvalidOperationException) { Notify("音效暂不可用", "可以在猫咪小屋关闭互动音效。"); }
        }
        private void Save()
        {
            dirty = true;
            try { store.Save(state); saveProblem = dirty = false; }
            catch (IOException) { StorageNotice(); }
            catch (UnauthorizedAccessException) { StorageNotice(); }
        }
        private void StorageNotice()
        {
            if (!saveProblem) Notify("存档暂时无法写入", "当前互动仍然有效。下次互动或退出时会再次保存。");
            saveProblem = true;
        }
        private void Notify(string heading, string message)
        {
            tray.ShowBalloonTip(4000, heading, message, Forms.ToolTipIcon.Info);
        }
        private void OpenSettings()
        {
            if (settings == null)
            {
                settings = new SettingsWindow(state.Options.Copy(), state.Journal, delegate(PetOptions changed)
                {
                    changed.Normalize();
                    state.Options = changed.Copy();
                    cat.ApplyOptions(state.Options);
                    if (!focus.IsRunning) tray.Text = TrayTitle();
                    Save();
                }, Do);
                settings.Closed += delegate { settings = null; };
                settings.Show();
            }
            if (settings.WindowState == WindowState.Minimized) settings.WindowState = WindowState.Normal;
            settings.Activate();
        }
        private void OpenGuide()
        {
            try
            {
                string guide = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "使用手册.html");
                if (!File.Exists(guide))
                {
                    Directory.CreateDirectory(directory);
                    guide = Path.Combine(directory, "盖使用手册.html");
                    using (var resource = Art.Resource("guide.html"))
                    using (var file = File.Create(guide)) resource.CopyTo(file);
                }
                Process.Start(new ProcessStartInfo(guide) { UseShellExecute = true });
            }
            catch (Exception ex)
            {
                if (!(ex is IOException || ex is UnauthorizedAccessException || ex is Win32Exception)) throw;
                MessageBox.Show("请用浏览器打开软件旁边的《使用手册.html》。\n" + ex.Message, "盖 · 使用手册");
            }
        }
        public void Dispose()
        {
            exiting = true;
            clock.Stop();
            if (dirty) Save();
            tray.Visible = false;
            tray.Dispose();
            menu.Dispose();
            menuFont.Dispose();
            icon.Dispose();
            sounds.Dispose();
        }
    }
}
