using System;
using System.Collections.Generic;
using System.Globalization;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Markup;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Shapes;

namespace Mistpaw
{
    internal sealed class SettingsWindow : Window
    {
        private static readonly Brush Paper = ColorBrush("#F8F6EF");
        private static readonly Brush Surface = ColorBrush("#FFFEF9");
        private static readonly Brush Ink = ColorBrush("#24382E");
        private static readonly Brush Muted = ColorBrush("#526057");
        private static readonly Brush Rule = ColorBrush("#DFE2D6");
        private static readonly Brush Forest = ColorBrush("#1F4839");

        private readonly PetOptions initial;
        private readonly Action<PetOptions> save;
        private readonly Action<string> invoke;
        private readonly List<Grid> responsiveRows = new List<Grid>();
        private readonly List<RadioButton> frequencies = new List<RadioButton>();
        private readonly TextBlock[] counts = new TextBlock[4];
        private readonly TextBox nameEditor = new TextBox();
        private readonly TextBox minutesEditor = new TextBox();
        private readonly Slider sizeEditor = new Slider();
        private readonly TextBlock namePreview = new TextBlock();
        private readonly TextBlock sizePreview = new TextBlock();
        private readonly TextBlock lastFeed = new TextBlock();
        private readonly TextBlock error = new TextBlock();
        private readonly Image portrait = new Image();
        private readonly TabControl pages = new TabControl();
        private CheckBox drivingEditor, roamEditor, bubblesEditor, soundEditor, topmostEditor;

        public SettingsWindow(PetOptions current, CatJournal journal, Action<PetOptions> save, Action<string> invoke)
        {
            this.initial = current.Copy();
            this.save = save;
            this.invoke = invoke;
            Title = "盖 · 猫咪小屋";
            Background = Paper;
            Foreground = Ink;
            FontFamily = new FontFamily("Microsoft YaHei UI, Microsoft YaHei, Segoe UI");
            FontSize = 14;
            UseLayoutRounding = true;
            SnapsToDevicePixels = true;
            WindowStartupLocation = WindowStartupLocation.CenterScreen;
            Rect area = SystemParameters.WorkArea;
            Width = Math.Min(740, area.Width - 12);
            Height = Math.Min(792, area.Height - 16);
            MinWidth = Math.Min(470, Width);
            MinHeight = Math.Min(390, Height);
            Icon = Art.Pose("sit");
            Resources = (ResourceDictionary)XamlReader.Parse(Styles);

            Grid shell = new Grid();
            shell.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            shell.RowDefinitions.Add(new RowDefinition());
            shell.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            AddTo(shell, Header(), 0, 0);
            pages.Style = (Style)Resources["Pages"];
            pages.ItemContainerStyle = (Style)Resources["PageTab"];
            pages.Items.Add(new TabItem { Header = "生活设置", Content = Scroll(SettingsPage()) });
            pages.Items.Add(new TabItem { Header = "陪伴手帐", Content = Scroll(JournalPage()) });
            pages.SelectedIndex = 0;
            AddTo(shell, pages, 1, 0);
            AddTo(shell, Footer(), 2, 0);
            Content = shell;

            nameEditor.TextChanged += delegate { UpdatePreview(); };
            sizeEditor.ValueChanged += delegate { UpdatePreview(); };
            SizeChanged += delegate { Reflow(ActualWidth); };
            PreviewKeyDown += delegate(object sender, KeyEventArgs args) {
                if (args.Key == Key.Escape) { args.Handled = true; Close(); }
            };
            UpdatePreview();
            RefreshJournal(journal);
            Reflow(Width);
        }

        private static SolidColorBrush ColorBrush(string color)
        {
            SolidColorBrush brush = new SolidColorBrush((Color)ColorConverter.ConvertFromString(color));
            brush.Freeze();
            return brush;
        }

        private static void AddTo(Grid grid, UIElement item, int row, int column)
        {
            Grid.SetRow(item, row);
            Grid.SetColumn(item, column);
            grid.Children.Add(item);
        }

        private static TextBlock Label(string text, double size, Brush color, bool bold)
        {
            return new TextBlock {
                Text = text, FontSize = size, Foreground = color,
                FontWeight = bold ? FontWeights.SemiBold : FontWeights.Normal,
                TextWrapping = TextWrapping.Wrap, VerticalAlignment = VerticalAlignment.Center
            };
        }

        private Button ActionButton(string text, Action click, string style)
        {
            Button button = new Button { Content = text, Style = (Style)Resources[style] };
            button.Click += delegate { click(); };
            return button;
        }

        private UIElement Header()
        {
            Grid grid = new Grid { Margin = new Thickness(24, 16, 24, 9) };
            grid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            grid.ColumnDefinitions.Add(new ColumnDefinition());
            grid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            Viewbox pawMark = (Viewbox)XamlReader.Parse(@"
<Viewbox xmlns='http://schemas.microsoft.com/winfx/2006/xaml/presentation' Width='23' Height='23'>
  <Canvas Width='32' Height='32'>
    <Path Fill='#F4D38B' Data='M5.6,24 C5.6,20.5 8.1,20.2 10.2,16.8 C12.9,12.5 17.1,12.4 20.3,16.5 C22.5,19.4 26.1,20.1 26.1,23.5 C26.1,27.7 22.3,28.7 18.5,27.3 C15.9,26.3 14,26.4 11.1,27.5 C8.3,28.3 5.6,27.4 5.6,24 Z'/>
    <Ellipse Canvas.Left='2.5' Canvas.Top='10.8' Width='5.3' Height='7.2' Fill='#F4D38B'/>
    <Ellipse Canvas.Left='9.1' Canvas.Top='4' Width='5.7' Height='8.1' Fill='#F4D38B'/>
    <Ellipse Canvas.Left='17.1' Canvas.Top='3.5' Width='5.8' Height='8.1' Fill='#F4D38B'/>
    <Ellipse Canvas.Left='24.1' Canvas.Top='10.2' Width='5.3' Height='7.3' Fill='#F4D38B'/>
  </Canvas>
</Viewbox>");
            Border mark = new Border { CornerRadius = new CornerRadius(11), Background = Forest, Width = 38, Height = 38, Child = pawMark };
            AddTo(grid, mark, 0, 0);
            TextBlock title = Label("猫咪小屋", 23, Ink, true);
            title.Margin = new Thickness(12, 0, 0, 1);
            AddTo(grid, title, 0, 1);
            Button help = ActionButton("使用手册", delegate { invoke("guide"); }, "Secondary");
            AutomationProperties.SetHelpText(help, "用默认浏览器打开离线动图手册");
            AddTo(grid, help, 0, 2);
            return grid;
        }

        private static ScrollViewer Scroll(UIElement content)
        {
            return new ScrollViewer {
                VerticalScrollBarVisibility = ScrollBarVisibility.Auto,
                HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled,
                PanningMode = PanningMode.VerticalOnly, CanContentScroll = false,
                Focusable = false, Content = content
            };
        }

        private UIElement SettingsPage()
        {
            StackPanel page = new StackPanel { Margin = new Thickness(24, 16, 24, 20) };
            page.Children.Add(Hero());
            StackPanel appearance = AddSection(page, "外观");
            nameEditor.Style = (Style)Resources["Field"];
            nameEditor.Text = initial.Name;
            nameEditor.ToolTip = "可以输入 1 至 18 个字符。";
            Row(appearance, "猫咪名字", "给它起一个你习惯叫的名字。", nameEditor, true);
            Grid size = new Grid();
            size.ColumnDefinitions.Add(new ColumnDefinition());
            size.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            sizeEditor.Minimum = 100;
            sizeEditor.Maximum = 260;
            sizeEditor.Value = initial.Size;
            sizeEditor.TickFrequency = 1;
            sizeEditor.IsSnapToTickEnabled = true;
            sizeEditor.IsMoveToPointEnabled = true;
            sizeEditor.SmallChange = 1;
            sizeEditor.LargeChange = 10;
            sizeEditor.VerticalAlignment = VerticalAlignment.Center;
            AutomationProperties.SetName(sizeEditor, "桌宠大小");
            sizePreview.FontWeight = FontWeights.SemiBold;
            sizePreview.Foreground = Forest;
            sizePreview.Width = 37;
            sizePreview.TextAlignment = TextAlignment.Right;
            sizePreview.VerticalAlignment = VerticalAlignment.Center;
            AddTo(size, sizeEditor, 0, 0);
            AddTo(size, sizePreview, 0, 1);
            Row(appearance, "桌宠大小", "设置角色显示尺寸，100 至 260 个逻辑像素。", size, true);
            drivingEditor = Toggle(appearance, "驾驶模式", "让盖开车，用车灯、兜风和倒车代替日常互动。", initial.Driving, false);
            drivingEditor.Checked += delegate { UpdatePreview(); };
            drivingEditor.Unchecked += delegate { UpdatePreview(); };

            StackPanel habits = AddSection(page, "日常习惯");
            roamEditor = Toggle(habits, "自主巡视", "让它偶尔离开原地，在桌面散步。", initial.Roam);
            UniformGrid choices = new UniformGrid { Rows = 1, Columns = 3 };
            string[] names = { "悠闲", "日常", "活泼" };
            for (int i = 0; i < names.Length; i++) {
                RadioButton choice = new RadioButton {
                    GroupName = "PetActivity", Content = names[i],
                    IsChecked = i == initial.Activity, Style = (Style)Resources["Pill"]
                };
                frequencies.Add(choice);
                choices.Children.Add(choice);
            }
            Row(habits, "活动频率", "选择猫咪平时活动的节奏。", choices, true);
            bubblesEditor = Toggle(habits, "对话气泡", "显示猫咪在身边的小声回应。", initial.Bubbles);
            soundEditor = Toggle(habits, "互动音效", "互动时播放短音效。", initial.Sound);
            topmostEditor = Toggle(habits, "保持置顶", "让猫咪显示在普通窗口上方。", initial.Topmost, false);

            StackPanel focus = AddSection(page, "专注陪伴");
            DockPanel duration = new DockPanel { LastChildFill = true };
            TextBlock unit = Label("分钟", 13, Muted, false);
            unit.Margin = new Thickness(8, 0, 0, 0);
            DockPanel.SetDock(unit, Dock.Right);
            duration.Children.Add(unit);
            minutesEditor.Style = (Style)Resources["Field"];
            minutesEditor.Text = initial.FocusMinutes.ToString(CultureInfo.InvariantCulture);
            AutomationProperties.SetName(minutesEditor, "专注时长（分钟）");
            duration.Children.Add(minutesEditor);
            Row(focus, "专注时长", "每次陪伴计时可设为 1 至 180 分钟。", duration, false);
            return page;
        }

        private UIElement Hero()
        {
            Grid scene = new Grid { Height = 132, ClipToBounds = true };
            Border background = new Border {
                Background = Forest, BorderBrush = ColorBrush("#335846"), BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(14), Child = scene
            };
            // A small moon and contour lines frame the live size preview.
            Canvas vignette = new Canvas {
                Width = 186, Height = 132, HorizontalAlignment = HorizontalAlignment.Right,
                VerticalAlignment = VerticalAlignment.Center, IsHitTestVisible = false, ClipToBounds = true
            };
            Ellipse glow = new Ellipse { Width = 102, Height = 102, Fill = ColorBrush("#E1BF79") };
            Canvas.SetLeft(glow, 71); Canvas.SetTop(glow, 13);
            vignette.Children.Add(glow);
            Path contours = new Path {
                Stroke = ColorBrush("#70947C"), StrokeThickness = 0.9,
                Data = Geometry.Parse("M 8,123 Q 39,90 77,104 T 180,98 M 1,130 Q 41,98 76,110 T 181,106 M 18,131 Q 46,107 78,116 T 180,114 M 18,21 L 18,31 M 13,26 L 23,26 M 54,48 L 54,54 M 51,51 L 57,51")
            };
            vignette.Children.Add(contours);
            portrait.Source = Art.Pose("sit");
            portrait.Stretch = Stretch.Uniform;
            portrait.VerticalAlignment = VerticalAlignment.Bottom;
            portrait.HorizontalAlignment = HorizontalAlignment.Right;
            portrait.Margin = new Thickness(0, 3, 23, 2);
            RenderOptions.SetBitmapScalingMode(portrait, BitmapScalingMode.HighQuality);
            AutomationProperties.SetName(portrait, "银黑长毛猫的大小预览");
            scene.Children.Add(vignette);
            scene.Children.Add(portrait);

            StackPanel words = new StackPanel {
                VerticalAlignment = VerticalAlignment.Center,
                Margin = new Thickness(21, 0, 175, 0), IsHitTestVisible = false
            };
            words.Children.Add(Label("桌 面 预 览", 11, ColorBrush("#E5CD8F"), true));
            namePreview.FontSize = 25;
            namePreview.FontWeight = FontWeights.SemiBold;
            namePreview.Foreground = ColorBrush("#FFFEF6");
            namePreview.Margin = new Thickness(0, 3, 0, 5);
            namePreview.TextTrimming = TextTrimming.CharacterEllipsis;
            words.Children.Add(namePreview);
            words.Children.Add(Label("银黑虎斑  ·  长毛", 12, ColorBrush("#C6D8CB"), false));
            scene.Children.Add(words);
            return background;
        }

        private static StackPanel AddSection(StackPanel page, string title)
        {
            TextBlock heading = Label(title, 17, Ink, true);
            heading.Margin = new Thickness(1, 20, 0, 9);
            page.Children.Add(heading);
            StackPanel rows = new StackPanel();
            page.Children.Add(new Border {
                BorderThickness = new Thickness(1), BorderBrush = Rule, CornerRadius = new CornerRadius(10),
                Background = Surface, Padding = new Thickness(14, 1, 14, 1), Child = rows
            });
            return rows;
        }

        private void Row(StackPanel section, string title, string hint, FrameworkElement editor, bool separator)
        {
            Grid grid = new Grid { Margin = new Thickness(0, 9, 0, 9) };
            grid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            grid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            grid.ColumnDefinitions.Add(new ColumnDefinition());
            grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(225) });
            StackPanel copy = new StackPanel { VerticalAlignment = VerticalAlignment.Center };
            copy.Children.Add(Label(title, 14, Ink, true));
            TextBlock note = Label(hint, 12, Muted, false);
            note.Margin = new Thickness(0, 3, 8, 0);
            copy.Children.Add(note);
            AddTo(grid, copy, 0, 0);
            editor.VerticalAlignment = VerticalAlignment.Center;
            AutomationProperties.SetName(editor, title);
            AutomationProperties.SetHelpText(editor, hint);
            AddTo(grid, editor, 0, 1);
            responsiveRows.Add(grid);
            section.Children.Add(grid);
            if (separator) section.Children.Add(new Border { Height = 1, Background = Rule });
        }

        private CheckBox Toggle(StackPanel section, string title, string hint, bool value, bool separator = true)
        {
            CheckBox editor = new CheckBox {
                IsChecked = value, Style = (Style)Resources["Switch"], HorizontalAlignment = HorizontalAlignment.Right
            };
            Row(section, title, hint, editor, separator);
            return editor;
        }

        private void Reflow(double width)
        {
            foreach (Grid row in responsiveRows) {
                FrameworkElement editor = (FrameworkElement)row.Children[1];
                bool toggle = editor is CheckBox;
                bool stack = width < 572 && !toggle;
                row.ColumnDefinitions[1].Width = stack ? new GridLength(0) : new GridLength(toggle ? 54 : 225);
                Grid.SetColumn(editor, stack ? 0 : 1);
                Grid.SetRow(editor, stack ? 1 : 0);
                editor.Margin = stack ? new Thickness(0, 8, 0, 1) : new Thickness(8, 0, 0, 0);
            }
        }

        private UIElement JournalPage()
        {
            StackPanel page = new StackPanel { Margin = new Thickness(24, 16, 24, 20) };
            Grid cover = new Grid { MinHeight = 105 };
            cover.ColumnDefinitions.Add(new ColumnDefinition());
            cover.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(132) });
            StackPanel heading = new StackPanel { VerticalAlignment = VerticalAlignment.Center };
            heading.Children.Add(Label("陪伴记录", 23, Forest, true));
            TextBlock sub = Label("从第一次摸头开始，记下你们的小日常。", 13, Muted, false);
            sub.Margin = new Thickness(0, 6, 0, 0);
            heading.Children.Add(sub);
            AddTo(cover, heading, 0, 0);
            Image sleeping = new Image { Source = Art.Pose(initial.Driving ? "drive" : "sleep"), MaxWidth = 123, MaxHeight = 94, Stretch = Stretch.Uniform };
            RenderOptions.SetBitmapScalingMode(sleeping, BitmapScalingMode.HighQuality);
            AddTo(cover, sleeping, 0, 1);
            page.Children.Add(new Border {
                CornerRadius = new CornerRadius(12), Background = ColorBrush("#E9EBDC"),
                Padding = new Thickness(18, 3, 13, 3), Child = cover
            });
            StackPanel ledger = AddSection(page, "累计陪伴");
            string[] labels = { "摸头次数", "投喂次数", "游戏次数", "完成专注" };
            for (int i = 0; i < labels.Length; i++) {
                counts[i] = Label("", 18, Forest, true);
                counts[i].TextAlignment = TextAlignment.Right;
                LedgerRow(ledger, labels[i], counts[i]);
            }
            lastFeed.Foreground = Muted;
            lastFeed.TextAlignment = TextAlignment.Right;
            lastFeed.TextWrapping = TextWrapping.Wrap;
            LedgerRow(ledger, "最近投喂", lastFeed);
            StackPanel quick = AddSection(page, "和它玩一会儿");
            WrapPanel actions = new WrapPanel { Margin = new Thickness(0, 8, 0, 8) };
            string[] names = initial.Driving ? new[] { "闪灯招呼", "环屏兜风", "倒车入位", "停车休息" } : new[] { "摸摸头", "喂小鱼", "丢毛线球" };
            string[] commands = initial.Driving ? new[] { "flash", "cruise", "reverse", "park" } : new[] { "pet", "feed", "yarn" };
            for (int i = 0; i < names.Length; i++) {
                string command = commands[i];
                Button button = ActionButton(names[i], delegate { invoke(command); }, "Secondary");
                button.Margin = new Thickness(0, 3, 8, 3);
                actions.Children.Add(button);
            }
            quick.Children.Add(actions);
            return page;
        }

        private static void LedgerRow(StackPanel ledger, string title, TextBlock value)
        {
            if (ledger.Children.Count > 0) ledger.Children.Add(new Border { Height = 1, Background = Rule });
            Grid item = new Grid { Margin = new Thickness(1, 11, 1, 11) };
            item.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(110) });
            item.ColumnDefinitions.Add(new ColumnDefinition());
            AddTo(item, Label(title, 14, Ink, false), 0, 0);
            AddTo(item, value, 0, 1);
            ledger.Children.Add(item);
        }

        public void RefreshJournal(CatJournal journal)
        {
            int[] values = { journal.Pets, journal.Feeds, journal.Games, journal.FocusSessions };
            for (int i = 0; i < values.Length; i++) counts[i].Text = values[i].ToString("N0") + " 次";
            lastFeed.Text = String.IsNullOrWhiteSpace(journal.LastFeedText) ? "尚未投喂" : journal.LastFeedText;
        }

        private UIElement Footer()
        {
            Grid footer = new Grid();
            footer.ColumnDefinitions.Add(new ColumnDefinition());
            footer.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            footer.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            error.Foreground = ColorBrush("#984126");
            error.FontSize = 12;
            error.TextWrapping = TextWrapping.Wrap;
            error.VerticalAlignment = VerticalAlignment.Center;
            error.Margin = new Thickness(0, 0, 8, 0);
            AddTo(footer, error, 0, 0);
            Button cancel = ActionButton("取消", Close, "Secondary");
            cancel.Margin = new Thickness(0, 0, 8, 0);
            AddTo(footer, cancel, 0, 1);
            Button commit = ActionButton("保存设置", Commit, "Primary");
            commit.IsDefault = true;
            AddTo(footer, commit, 0, 2);
            return new Border {
                Padding = new Thickness(24, 11, 24, 11), BorderThickness = new Thickness(0, 1, 0, 0),
                Background = Surface, BorderBrush = Rule, Child = footer
            };
        }

        private void UpdatePreview()
        {
            string name = nameEditor.Text.Trim();
            namePreview.Text = name.Length == 0 ? PetOptions.DefaultName : name;
            sizePreview.Text = ((int)Math.Round(sizeEditor.Value)).ToString(CultureInfo.InvariantCulture);
            portrait.Height = 70 + (sizeEditor.Value - 100) * 0.35;
            bool driving = drivingEditor != null && drivingEditor.IsChecked == true;
            portrait.Width = Math.Min(170, portrait.Height * (driving ? 1.5 : 1.20));
            portrait.Source = Art.Pose(driving ? "drive" : "sit");
            AutomationProperties.SetName(portrait, driving ? "盖开车的大小预览" : "银黑长毛猫的大小预览");
            if (roamEditor != null) roamEditor.IsEnabled = !driving;
        }

        private void Invalid(TextBox field, string message)
        {
            error.Text = message;
            pages.SelectedIndex = 0;
            field.Dispatcher.BeginInvoke(new Action(delegate {
                field.BringIntoView();
                field.Focus();
                field.SelectAll();
            }));
        }

        private void Commit()
        {
            string name = nameEditor.Text.Trim();
            int nameLength = new StringInfo(name).LengthInTextElements;
            if (nameLength < 1 || nameLength > 18 || Array.Exists(name.ToCharArray(), Char.IsControl)) {
                Invalid(nameEditor, "请填写 1 至 18 个可显示字符的猫咪名字。"); return;
            }
            int minutes;
            if (!Int32.TryParse(minutesEditor.Text.Trim(), NumberStyles.None, CultureInfo.InvariantCulture, out minutes) ||
                minutes < 1 || minutes > 180) { Invalid(minutesEditor, "专注时长须为 1 至 180 之间的整数。"); return; }
            PetOptions result = initial.Copy();
            result.Name = name;
            result.Size = (int)Math.Round(sizeEditor.Value);
            result.Activity = frequencies.FindIndex(delegate(RadioButton button) { return button.IsChecked == true; });
            result.Roam = roamEditor.IsChecked == true;
            result.Driving = drivingEditor.IsChecked == true;
            result.Bubbles = bubblesEditor.IsChecked == true;
            result.Sound = soundEditor.IsChecked == true;
            result.Topmost = topmostEditor.IsChecked == true;
            result.FocusMinutes = minutes;
            save(result);
            Close();
        }

        private const string Styles = @"
<ResourceDictionary xmlns='http://schemas.microsoft.com/winfx/2006/xaml/presentation' xmlns:x='http://schemas.microsoft.com/winfx/2006/xaml'>
  <Style x:Key='Secondary' TargetType='Button'>
    <Setter Property='Background' Value='#FFFEF9'/><Setter Property='Foreground' Value='#274738'/>
    <Setter Property='BorderBrush' Value='#B8C5B7'/><Setter Property='BorderThickness' Value='1'/>
    <Setter Property='Padding' Value='14,6'/><Setter Property='MinHeight' Value='32'/>
    <Setter Property='FontSize' Value='13'/><Setter Property='Cursor' Value='Hand'/>
    <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='Button'>
      <Border x:Name='edge' CornerRadius='7' Background='{TemplateBinding Background}' BorderBrush='{TemplateBinding BorderBrush}' BorderThickness='{TemplateBinding BorderThickness}' Padding='{TemplateBinding Padding}'>
        <ContentPresenter HorizontalAlignment='Center' VerticalAlignment='Center' RecognizesAccessKey='True'/>
      </Border>
      <ControlTemplate.Triggers>
        <Trigger Property='IsMouseOver' Value='True'><Setter TargetName='edge' Property='Opacity' Value='0.80'/></Trigger>
        <Trigger Property='IsPressed' Value='True'><Setter TargetName='edge' Property='Opacity' Value='0.66'/></Trigger>
        <Trigger Property='IsKeyboardFocused' Value='True'><Setter TargetName='edge' Property='BorderBrush' Value='#AB772D'/><Setter TargetName='edge' Property='BorderThickness' Value='2'/></Trigger>
      </ControlTemplate.Triggers>
    </ControlTemplate></Setter.Value></Setter>
  </Style>
  <Style x:Key='Primary' TargetType='Button' BasedOn='{StaticResource Secondary}'>
    <Setter Property='Background' Value='#24513D'/><Setter Property='BorderBrush' Value='#24513D'/><Setter Property='Foreground' Value='White'/>
    <Setter Property='FontWeight' Value='SemiBold'/><Setter Property='Padding' Value='20,7'/>
  </Style>
  <Style x:Key='Field' TargetType='TextBox'>
    <Setter Property='MinHeight' Value='33'/><Setter Property='Padding' Value='8,4'/><Setter Property='VerticalContentAlignment' Value='Center'/>
    <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='TextBox'>
      <Border x:Name='frame' CornerRadius='6' BorderBrush='#BAC6B7' BorderThickness='1' Background='#FFFFFF' Padding='{TemplateBinding Padding}'>
        <ScrollViewer x:Name='PART_ContentHost' VerticalAlignment='Center'/>
      </Border>
      <ControlTemplate.Triggers><Trigger Property='IsKeyboardFocused' Value='True'><Setter TargetName='frame' Property='BorderBrush' Value='#2A644B'/><Setter TargetName='frame' Property='BorderThickness' Value='2'/></Trigger></ControlTemplate.Triggers>
    </ControlTemplate></Setter.Value></Setter>
  </Style>
  <Style x:Key='Switch' TargetType='CheckBox'>
    <Setter Property='Cursor' Value='Hand'/>
    <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='CheckBox'>
      <Grid Width='47' Height='32' Background='Transparent'>
        <Border x:Name='track' Width='42' Height='24' Background='#D3D8CD' BorderBrush='#8F9C8D' BorderThickness='1' CornerRadius='12'/>
        <Ellipse x:Name='thumb' Width='16' Height='16' Fill='#FEFFF9' Stroke='#899685' StrokeThickness='1' HorizontalAlignment='Left' VerticalAlignment='Center' Margin='7,0,0,0'/>
      </Grid>
      <ControlTemplate.Triggers>
        <Trigger Property='IsChecked' Value='True'><Setter TargetName='track' Property='Background' Value='#38664E'/><Setter TargetName='track' Property='BorderBrush' Value='#38664E'/><Setter TargetName='thumb' Property='HorizontalAlignment' Value='Right'/><Setter TargetName='thumb' Property='Margin' Value='0,0,7,0'/><Setter TargetName='thumb' Property='Stroke' Value='#FEFFF9'/></Trigger>
        <Trigger Property='IsKeyboardFocused' Value='True'><Setter TargetName='track' Property='BorderBrush' Value='#B37D2E'/><Setter TargetName='track' Property='BorderThickness' Value='2'/></Trigger>
      </ControlTemplate.Triggers>
    </ControlTemplate></Setter.Value></Setter>
  </Style>
  <Style x:Key='Pill' TargetType='RadioButton'>
    <Setter Property='FontSize' Value='13'/><Setter Property='Cursor' Value='Hand'/><Setter Property='Margin' Value='2,0,0,0'/>
    <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='RadioButton'>
      <Border x:Name='edge' CornerRadius='5' Background='#F1F2EA' BorderBrush='#DCE1D5' BorderThickness='1' Padding='3,6'>
        <ContentPresenter HorizontalAlignment='Center' VerticalAlignment='Center'/>
      </Border>
      <ControlTemplate.Triggers>
        <Trigger Property='IsChecked' Value='True'><Setter TargetName='edge' Property='Background' Value='#315A44'/><Setter Property='Foreground' Value='White'/></Trigger>
        <Trigger Property='IsKeyboardFocused' Value='True'><Setter TargetName='edge' Property='BorderBrush' Value='#B37D2E'/><Setter TargetName='edge' Property='BorderThickness' Value='2'/></Trigger>
      </ControlTemplate.Triggers>
    </ControlTemplate></Setter.Value></Setter>
  </Style>
  <Style x:Key='Pages' TargetType='TabControl'>
    <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='TabControl'>
      <Grid KeyboardNavigation.TabNavigation='Local'>
        <Grid.RowDefinitions><RowDefinition Height='Auto'/><RowDefinition Height='*'/></Grid.RowDefinitions>
        <Border BorderBrush='#D7DDCF' BorderThickness='0,0,0,1'><TabPanel IsItemsHost='True' Margin='24,0,0,0' HorizontalAlignment='Left' KeyboardNavigation.TabIndex='1'/></Border>
        <ContentPresenter Grid.Row='1' x:Name='PART_SelectedContentHost' ContentSource='SelectedContent' KeyboardNavigation.TabIndex='2'/>
      </Grid>
    </ControlTemplate></Setter.Value></Setter>
  </Style>
  <Style x:Key='PageTab' TargetType='TabItem'>
    <Setter Property='FontWeight' Value='SemiBold'/><Setter Property='Foreground' Value='#5D695F'/><Setter Property='Cursor' Value='Hand'/>
    <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='TabItem'>
      <Border x:Name='edge' Padding='3,8,3,8' Margin='0,0,24,0' Background='Transparent' BorderBrush='Transparent' BorderThickness='0,0,0,3'>
        <ContentPresenter ContentSource='Header' HorizontalAlignment='Center' VerticalAlignment='Center'/>
      </Border>
      <ControlTemplate.Triggers>
        <Trigger Property='IsSelected' Value='True'><Setter Property='Foreground' Value='#284A35'/><Setter TargetName='edge' Property='BorderBrush' Value='#38664E'/></Trigger>
        <Trigger Property='IsKeyboardFocused' Value='True'><Setter TargetName='edge' Property='Background' Value='#E2E8DA'/></Trigger>
      </ControlTemplate.Triggers>
    </ControlTemplate></Setter.Value></Setter>
  </Style>
</ResourceDictionary>";
    }
}
