using System;
using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using Forms = System.Windows.Forms;
using PxPoint = System.Drawing.Point;

// Runs the shipped assembly on a private Windows desktop. Never switch desktops or move the cursor.
internal static class Integration
{
    const BindingFlags Members = BindingFlags.Instance | BindingFlags.Public | BindingFlags.NonPublic;
    static readonly string[] Poses = { "sit", "pet", "sleep", "eat", "groom", "carry", "pounce", "walk1", "walk2" };
    static object Host, State, Journal;
    static Window Cat;
    static Forms.NotifyIcon Tray;
    static Forms.ContextMenuStrip Menu;

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct StartupInfo {
        public int Size; public string Reserved, Desktop, Title;
        public int X, Y, Width, Height, Columns, Rows, Attributes, Flags;
        public short Show, ReservedBytes; public IntPtr ReservedPtr, Input, Output, Error;
    }
    [StructLayout(LayoutKind.Sequential)]
    struct ProcessInfo { public IntPtr Process, Thread; public int ProcessId, ThreadId; }
    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern IntPtr CreateDesktop(string name, IntPtr device, IntPtr mode, int flags, uint access, IntPtr security);
    [DllImport("user32.dll")] static extern bool CloseDesktop(IntPtr desktop);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern bool CreateProcess(string path, StringBuilder command, IntPtr procAttr, IntPtr threadAttr,
        bool inherit, int flags, IntPtr environment, string cwd, ref StartupInfo startup, out ProcessInfo info);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr handle);
    [DllImport("kernel32.dll")] static extern int WaitForSingleObject(IntPtr handle, int milliseconds);
    [DllImport("kernel32.dll")] static extern bool GetExitCodeProcess(IntPtr process, out int code);
    [DllImport("kernel32.dll")] static extern bool TerminateProcess(IntPtr process, int code);
    [DllImport("user32.dll")] static extern IntPtr WindowFromPoint(PxPoint point);
    [DllImport("user32.dll")] static extern bool IsWindow(IntPtr hwnd);
    [DllImport("user32.dll", EntryPoint="GetWindowLongW")] static extern int GetWindowLong(IntPtr hwnd, int index);

    [STAThread]
    static int Main(string[] args)
    {
        try {
            if (args.Length == 2) {
                string desktop = "MistpawTest-" + Guid.NewGuid().ToString("N");
                IntPtr handle = CreateDesktop(desktop, IntPtr.Zero, IntPtr.Zero, 0, 0x1ff, IntPtr.Zero);
                if (handle == IntPtr.Zero) throw new Win32Exception();
                try {
                    foreach (string stage in new[] { "exercise", "restart" }) RunChild(desktop, stage, args[0], args[1]);
                } finally { CloseDesktop(handle); }
            } else if (args.Length == 4) {
                using (var log = new StreamWriter(args[3], false, new UTF8Encoding(false)) { AutoFlush = true }) {
                    Console.SetOut(log);
                    try { Exercise(Assembly.Load(File.ReadAllBytes(args[1])), args[2], args[0] == "restart"); }
                    catch (Exception ex) { Console.WriteLine(ex); return 1; }
                }
            } else { throw new ArgumentException("Expected executable path and an empty temporary directory."); }
            return 0;
        } catch (Exception ex) { Console.Error.WriteLine(ex.Message); return 1; }
    }

    static void RunChild(string desktop, string stage, string product, string root)
    {
        string self = Assembly.GetExecutingAssembly().Location;
        string log = Path.Combine(root, stage + ".log");
        var command = new StringBuilder(String.Join(" ", new[] { self, stage, product, root, log }.Select(s => "\"" + s + "\"")));
        var startup = new StartupInfo { Desktop = desktop };
        startup.Size = Marshal.SizeOf(startup);
        ProcessInfo child;
        if (!CreateProcess(self, command, IntPtr.Zero, IntPtr.Zero, false, 0x08000000, IntPtr.Zero, root, ref startup, out child))
            throw new Win32Exception();
        try {
            if (WaitForSingleObject(child.Process, 125000) != 0) {
                TerminateProcess(child.Process, 1);
                WaitForSingleObject(child.Process, 5000);
                throw new TimeoutException(stage + " exceeded 125 seconds");
            }
            if (File.Exists(log)) Console.Write(File.ReadAllText(log));
            int code;
            if (!GetExitCodeProcess(child.Process, out code) || code != 0) throw new Exception(stage + " failed");
        } finally { CloseHandle(child.Thread); CloseHandle(child.Process); }
    }

    static T Field<T>(object target, string name)
    {
        var field = target.GetType().GetField(name, Members);
        if (field == null) throw new MissingFieldException(target.GetType().Name, name);
        return (T)field.GetValue(target);
    }
    static T Property<T>(object target, string name)
    {
        return (T)target.GetType().GetProperty(name, Members).GetValue(target, null);
    }
    static void Check(bool success, string name)
    {
        if (!success) throw new Exception("FAILED: " + name);
        Console.WriteLine("PASS " + name);
    }
    static string Motion() { return Field<object>(Cat, "state").ToString(); }
    static int Count(string field) { return Property<int>(Journal, field); }
    static void Pump(int milliseconds)
    {
        var frame = new DispatcherFrame();
        var stop = new DispatcherTimer(DispatcherPriority.Background) { Interval = TimeSpan.FromMilliseconds(milliseconds) };
        stop.Tick += delegate { stop.Stop(); frame.Continue = false; };
        stop.Start(); Dispatcher.PushFrame(frame);
    }
    static bool Until(Func<bool> condition, int milliseconds)
    {
        var timer = Stopwatch.StartNew();
        while (!condition() && timer.ElapsedMilliseconds < milliseconds) Pump(35);
        return condition();
    }
    static void Select(string prefix)
    {
        if (!Menu.Visible) Menu.Show(new PxPoint(20, 20));
        var item = Menu.Items.OfType<Forms.ToolStripMenuItem>().First(i => i.Text.StartsWith(prefix, StringComparison.Ordinal));
        item.PerformClick();
        if (Menu.Visible) Menu.Close();
    }
    static void MouseEvent(MouseButton button, RoutedEvent routed)
    {
        // Exercise the real WPF input delegates without sending system-wide input.
        Cat.RaiseEvent(new MouseButtonEventArgs(Mouse.PrimaryDevice, Environment.TickCount, button) { RoutedEvent = routed });
    }
    static void LeftClick()
    {
        MouseEvent(MouseButton.Left, UIElement.MouseLeftButtonDownEvent);
        MouseEvent(MouseButton.Left, UIElement.MouseLeftButtonUpEvent);
    }

    static void Assets(Assembly product)
    {
        foreach (string name in Poses) {
            using (var stream = product.GetManifestResourceStream("Mistpaw." + name + ".png")) {
                var image = new PngBitmapDecoder(stream, BitmapCreateOptions.PreservePixelFormat, BitmapCacheOption.OnLoad).Frames[0];
                if (image.PixelWidth < 40 || image.PixelHeight < 40) throw new Exception("Invalid pose " + name);
            }
        }
        using (var stream = product.GetManifestResourceStream("Mistpaw.cat.ico"))
        using (var icon = new System.Drawing.Icon(stream)) {
            Check(icon.Width >= 16, "all nine PNG poses and the tray icon decode from the shipped exe");
        }
        foreach (string name in new[] { "purr", "trill", "chime" }) {
            using (var stream = product.GetManifestResourceStream("Mistpaw." + name + ".wav"))
            using (var player = new System.Media.SoundPlayer(stream)) { player.Load(); }
        }
        using (var reader = new StreamReader(product.GetManifestResourceStream("Mistpaw.guide.html"))) {
            string manual = reader.ReadToEnd();
            Check(manual.Contains("<svg") && manual.Contains("纸箱"), "three sound resources load and the bundled SVG manual is present");
        }
    }

    static PxPoint ScreenPoint(Visual visual, double x, double y)
    {
        var p = visual.PointToScreen(new Point(x, y));
        return new PxPoint((int)Math.Round(p.X), (int)Math.Round(p.Y));
    }
    static void HitTest(Window behind)
    {
        var drawing = (FrameworkElement)Cat.Content;
        int w = (int)Math.Ceiling(drawing.ActualWidth), h = (int)Math.Ceiling(drawing.ActualHeight);
        var image = new RenderTargetBitmap(w, h, 96, 96, PixelFormats.Pbgra32);
        image.Render(drawing);
        var pixels = new byte[w * h * 4];
        image.CopyPixels(pixels, w * 4, 0);
        int x = w / 2, y = h * 7 / 10;
        for (; y < h - 5 && pixels[(y * w + x) * 4 + 3] < 220; y++) {}
        IntPtr front = new WindowInteropHelper(Cat).Handle, back = new WindowInteropHelper(behind).Handle;
        Check(y < h - 5 && pixels[(2 * w + 2) * 4 + 3] == 0, "rendered portrait has opaque fur and transparent corners");
        PxPoint fur = ScreenPoint(drawing, x, y), corner = ScreenPoint(drawing, 2, 2);
        Check(WindowFromPoint(fur) == front && WindowFromPoint(corner) == back, "Win32 hit testing picks the cat's fur and passes a transparent corner to the window behind");
        Select("鼠标穿透"); Pump(90);
        Check((GetWindowLong(front, -20) & 0x20) != 0 && WindowFromPoint(fur) == back, "the click-through menu makes even opaque fur pass input to the underlying window");
        Select("隐藏");
        Tray.GetType().GetMethod("OnMouseDoubleClick", Members).Invoke(Tray,
            new object[] { new Forms.MouseEventArgs(Forms.MouseButtons.Left, 2, 0, 0, 0) });
        Pump(150);
        Check(Cat.IsVisible && (GetWindowLong(front, -20) & 0x20) == 0 && WindowFromPoint(fur) == front,
            "tray double-click recalls a hidden cat and restores input");
    }

    static void MigrationChecks(Assembly product, string root)
    {
        string data = Path.Combine(root, "migration");
        Directory.CreateDirectory(data);
        string path = Path.Combine(data, "state.xml");
        var storeType = product.GetType("Mistpaw.StateStore", true);
        object store = Activator.CreateInstance(storeType, Members, null, new object[] { data }, null);
        var load = storeType.GetMethod("Load", Members);
        var save = storeType.GetMethod("Save", Members);
        object[] flags = { false, false };
        object fresh = load.Invoke(store, flags);
        Check(Property<string>(Property<object>(fresh, "Options"), "Name") == "盖" && !(bool)flags[1],
            "a new profile uses the new default name with no legacy migration");

        const string legacy = "<CatState><Options><Name>小栗</Name><Size>184</Size></Options>" +
            "<Journal><Pets>11</Pets><Feeds>3</Feeds><Games>5</Games><FocusSessions>2</FocusSessions></Journal></CatState>";
        File.WriteAllText(path, "broken");
        File.WriteAllText(path + ".bak", legacy);
        object recovered = load.Invoke(store, flags);
        object options = Property<object>(recovered, "Options"), journal = Property<object>(recovered, "Journal");
        Check((bool)flags[0] && (bool)flags[1] && Property<string>(options, "Name") == "小栗" && Property<int>(options, "Size") == 184 &&
            Property<int>(journal, "Pets") == 11 && Property<int>(journal, "Feeds") == 3 &&
            Property<int>(journal, "Games") == 5 && Property<int>(journal, "FocusSessions") == 2,
            "legacy custom name, settings, and all counters survive backup recovery and migration");
        save.Invoke(store, new object[] { recovered });
        Check(File.ReadAllText(path + ".bak") == legacy, "migration after recovery preserves the last good backup");
        options.GetType().GetProperty("Name").SetValue(options, "雾爪", null);
        save.Invoke(store, new object[] { recovered });
        object reopened = load.Invoke(store, flags);
        Check(!(bool)flags[1] && Property<string>(Property<object>(reopened, "Options"), "Name") == "雾爪",
            "explicitly choosing the old name after migration persists on later launches");
    }

    static void Exercise(Assembly product, string root, bool restart)
    {
        Forms.Application.EnableVisualStyles();
        var app = new Application { ShutdownMode = ShutdownMode.OnExplicitShutdown };
        // Underlay lets us verify where the OS would actually dispatch a click.
        var desktop = SystemParameters.WorkArea;
        var behind = new Window { WindowStyle = WindowStyle.None, ResizeMode = ResizeMode.NoResize,
            Left = desktop.Left, Top = desktop.Top, Width = desktop.Width, Height = desktop.Height,
            ShowActivated = false, ShowInTaskbar = false, Background = Brushes.Ivory };
        behind.Show();
        string data = Path.Combine(root, "profile");
        if (!restart) {
            MigrationChecks(product, root);
            Directory.CreateDirectory(data);
            File.WriteAllText(Path.Combine(data, "state.xml"), "<CatState><Options><Name>雾爪</Name></Options></CatState>");
        }
        Host = Activator.CreateInstance(product.GetType("Mistpaw.DesktopApp", true), Members, null, new object[] { app, data }, null);
        try {
            Cat = Field<Window>(Host, "cat"); Menu = Field<Forms.ContextMenuStrip>(Host, "menu"); Tray = Field<Forms.NotifyIcon>(Host, "tray");
            State = Field<object>(Host, "state"); Journal = Property<object>(State, "Journal");
            Pump(350);
            Check(Cat.IsVisible && Cat.AllowsTransparency && Tray.Visible && Tray.ContextMenuStrip == Menu, "real desktop host starts with a transparent window and attached tray menu");
            if (restart) {
                object options = Property<object>(State, "Options");
                Check(Property<string>(options, "Name") == "银栗" && Property<int>(options, "Size") == 196 &&
                    Property<int>(options, "FocusMinutes") == 1 && !Property<bool>(options, "Bubbles"), "second process restores saved settings");
                Check(Count("Pets") == 1 && Count("Feeds") == 1 && Count("Games") == 3 && Count("FocusSessions") == 1,
                    "second process restores all four journal counters");
            } else {
                string startupSave = File.ReadAllText(Path.Combine(data, "state.xml"));
                Check(startupSave.Contains("<Version>2</Version>") && startupSave.Contains("<Name>盖</Name>") &&
                    Cat.Title == "盖 · 桌宠" && Tray.Text == "盖 · 桌面猫",
                    "startup persists the old default-name migration before any user action and shows the new brand");
                Check(product.GetName().Name == "盖" && product.GetName().Version == new Version(1, 0, 1, 0),
                    "release assembly has the renamed product and version 1.0.1");
                Assets(product);
                HitTest(behind);
                Controls();
                Check(File.Exists(Path.Combine(data, "state.xml")) && File.Exists(Path.Combine(data, "state.xml.bak")),
                    "isolated profile contains the primary save and its backup");
            }
            IntPtr handle = new WindowInteropHelper(Cat).Handle;
            app.Dispatcher.BeginInvoke(new Action(delegate { Select("退出"); }));
            app.Run();
            Check(!IsWindow(handle) && app.Dispatcher.HasShutdownFinished, "exit action shuts down the WPF dispatcher and native pet window");
        } finally { ((IDisposable)Host).Dispose(); }
    }

    static void Controls()
    {
        // Supply a simulated pointer displacement to the captured gesture; the system cursor stays untouched.
        var before = Cat.PointToScreen(new Point(0, 0));
        MouseEvent(MouseButton.Left, UIElement.MouseLeftButtonDownEvent);
        var pointer = Forms.Cursor.Position;
        Cat.GetType().GetField("downSpot", Members).SetValue(Cat, new PxPoint(pointer.X + 45, pointer.Y + 35));
        Cat.RaiseEvent(new MouseEventArgs(Mouse.PrimaryDevice, Environment.TickCount) { RoutedEvent = Mouse.MouseMoveEvent });
        Check(Motion() == "Carry" && Cat.PointToScreen(new Point(0, 0)) != before, "captured drag moves the real window and enters the carry pose");
        MouseEvent(MouseButton.Left, UIElement.MouseLeftButtonUpEvent);
        Check(Motion() == "Sit" && Count("Pets") == 0, "releasing a dragged cat puts it down without petting it");
        LeftClick();
        Check(Until(delegate { return Count("Pets") == 1; }, Forms.SystemInformation.DoubleClickTime + 1500) && Motion() == "Pet",
            "single-click gesture pets the cat once");
        LeftClick(); LeftClick();
        Check(Count("Games") == 1 && Count("Pets") == 1 && Motion() == "Yarn", "double-click throws yarn without also recording a pet");
        Window toy = Field<Window>(Cat, "toy");
        var p0 = toy.PointToScreen(new Point(0, 0)); Pump(240);
        Check(toy.IsVisible && toy.PointToScreen(new Point(0, 0)) != p0, "the visible yarn toy moves across desktop pixels");
        Check(Until(delegate { return !toy.IsVisible && Motion() != "Yarn"; }, 12000), "cat catches the yarn and returns to rest");
        MouseEvent(MouseButton.Right, UIElement.MouseRightButtonUpEvent);
        Check(Menu.Visible, "the pet's right-button handler opens its actual context menu");
        Select("喂小鱼");
        Check(Motion() == "Eat" && Count("Feeds") == 1 && Property<DateTime>(Journal, "LastFeedUtc") != DateTime.MinValue,
            "feeding changes the pose and records a meal timestamp");
        Select("追逐光标");
        Check(Motion() == "Chase" && Count("Games") == 2, "cursor chase starts from the shared menu");
        Check(Until(delegate { return Motion() != "Chase"; }, 14500), "cursor chase ends after the real 12-second interval");
        Select("纸箱捉迷藏");
        Check(Motion() == "Boxes" && Count("Games") == 3, "the three-box game opens and records a game");
        Select("睡一会儿"); Check(Motion() == "Sleep", "sleep menu action");
        Select("叫醒它"); Check(Motion() == "Sit", "wake menu action");

        // Exercise the same menu instance owned by the real notification icon.
        Tray.GetType().GetMethod("ShowContextMenu", Members).Invoke(Tray, null);
        Check(Menu.Visible, "notification-icon context menu opens on the private desktop");
        Select("猫咪小屋");
        Window settings = Field<Window>(Host, "settings");
        Check(settings != null && settings.IsVisible, "tray menu opens the live settings window");
        Field<TextBox>(settings, "nameEditor").Text = " 银栗 ";
        Field<Slider>(settings, "sizeEditor").Value = 196;
        Field<TextBox>(settings, "minutesEditor").Text = "1";
        Field<CheckBox>(settings, "bubblesEditor").IsChecked = false;
        Field<CheckBox>(settings, "roamEditor").IsChecked = false;
        var save = DescendantButton(settings, "保存设置");
        save.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
        object options = Property<object>(State, "Options");
        Check(Field<Window>(Host, "settings") == null && Property<string>(options, "Name") == "银栗" &&
            Property<int>(Field<object>(Cat, "options"), "Size") == 196, "saving from the visible window applies options to the live pet");
        Select("专注陪伴");
        Check(Motion() == "Focus" && Tray.Text.StartsWith("专注 "), "one-minute focus starts and updates the notification icon");
        Select("结束专注");
        Check(Count("FocusSessions") == 0 && Motion() != "Focus", "ending focus early leaves the completion counter unchanged");
        Select("专注陪伴");
        var elapsed = Stopwatch.StartNew();
        bool finished = Until(delegate { return Count("FocusSessions") == 1; }, 66500);
        Check(finished && elapsed.Elapsed.TotalSeconds >= 59 && Motion() != "Focus" && Tray.Text.StartsWith("银栗"),
            "a full minute of real time completes focus once and restores the normal tray text");
    }

    static Button DescendantButton(DependencyObject parent, string label)
    {
        for (int i = 0; i < VisualTreeHelper.GetChildrenCount(parent); i++) {
            DependencyObject child = VisualTreeHelper.GetChild(parent, i);
            Button b = child as Button;
            if (b != null && Object.Equals(b.Content, label)) return b;
            b = DescendantButton(child, label);
            if (b != null) return b;
        }
        return null;
    }
}
