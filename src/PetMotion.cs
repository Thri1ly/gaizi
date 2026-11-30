using System;
using System.Collections.Generic;
using System.Globalization;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace Mistpaw
{
    // WPF layout is measured in DIPs. Screen working areas and the cursor use physical pixels.
    internal static class OverlayNative
    {
        private const int ExtendedStyle = -20, Transparent = 0x20, NoActivate = 0x08000000, ToolWindow = 0x80;

        [DllImport("user32.dll", EntryPoint = "GetWindowLongW")]
        private static extern int GetStyle(IntPtr window, int index);
        [DllImport("user32.dll", EntryPoint = "SetWindowLongW")]
        private static extern int SetStyle(IntPtr window, int index, int value);
        [DllImport("user32.dll")]
        private static extern bool SetWindowPos(IntPtr window, IntPtr after, int x, int y, int width, int height, uint flags);

        public static void Configure(Window window, bool through)
        {
            var source = (HwndSource)PresentationSource.FromVisual(window);
            source.AddHook(NoFocus);
            SetTransparent(source.Handle, through);
        }
        public static void SetTransparent(IntPtr handle, bool through)
        {
            int style = GetStyle(handle, ExtendedStyle) | NoActivate | ToolWindow;
            SetStyle(handle, ExtendedStyle, through ? style | Transparent : style & ~Transparent);
        }
        private static IntPtr NoFocus(IntPtr hwnd, int msg, IntPtr wParam, IntPtr lParam, ref bool handled)
        {
            if (msg == 0x0021) { handled = true; return new IntPtr(3); } // WM_MOUSEACTIVATE → MA_NOACTIVATE.
            return IntPtr.Zero;
        }
        public static void Move(IntPtr handle, double x, double y)
        {
            SetWindowPos(handle, IntPtr.Zero, (int)Math.Round(x), (int)Math.Round(y), 0, 0, 0x0001 | 0x0004 | 0x0010);
        }
    }

    internal sealed class PetDrawing : FrameworkElement
    {
        private static readonly Brush Ink = Solid("#303D39"), Paper = Solid("#FCFAEF"), Mint = Solid("#8BB8A5");
        private static readonly Brush Pink = Solid("#E88382"), Peach = Solid("#EEAA78"), Cream = Solid("#FFF3CE");
        private static readonly Brush Shadow = Solid("#3F4541");
        private static readonly Typeface Body = new Typeface("Microsoft YaHei UI");
        private static readonly Pen BubbleOutline = FrozenPen(Solid("#9DAAA1"), 1);
        private static readonly Geometry Heart = Shape("M 0,3 C -9,-5 -12,5 0,13 C 12,5 9,-5 0,3 Z");
        private static readonly Geometry Fish = Shape("M -13,0 Q -4,-10 8,-2 L 15,-7 14,7 8,3 Q -4,10 -13,0 Z");
        private readonly Dictionary<string, BitmapSource> pictures = new Dictionary<string, BitmapSource>();
        private MotionState state;
        private double time, phase, pounceAt;
        private bool right;
        private int catSize = 160;
        private string message, textCache;
        private double cachedWidth, cachedDpi, dreamDpi;
        private FormattedText bubbleText, largeZ, smallZ;
        private int hidingBox, wrongBox;
        private double wrongAge;
        private bool driving, reversing;
        private double flash, wheelAngle;
        public void SetDrive(bool enabled, bool backing, double lights, double angle)
        {
            driving = enabled; reversing = backing; flash = lights; wheelAngle = angle;
        }
        public void SetBoxes(int hidden, int wrong, double age)
        {
            hidingBox = hidden;
            wrongBox = wrong;
            wrongAge = age;
        }
        public int BoxAt(Point mouse)
        {
            return BoxDrawing.Hit(mouse, ActualWidth, ActualHeight - catSize * .08, catSize);
        }

        public void DrawFrame(MotionState next, double t, double now, bool facesRight, int size, string speech, double pounced)
        {
            state = next; time = t; phase = now; right = facesRight;
            catSize = size; message = speech; pounceAt = pounced;
            InvalidateVisual();
        }

        internal static Brush Solid(string color)
        {
            var brush = new SolidColorBrush((Color)ColorConverter.ConvertFromString(color));
            brush.Freeze(); return brush;
        }
        internal static Pen FrozenPen(Brush color, double size)
        {
            var pen = new Pen(color, size);
            pen.StartLineCap = pen.EndLineCap = PenLineCap.Round;
            pen.LineJoin = PenLineJoin.Round;
            pen.Freeze(); return pen;
        }
        internal static Geometry Shape(string data)
        {
            Geometry shape = Geometry.Parse(data);
            shape.Freeze(); return shape;
        }
        private BitmapSource Picture(string pose)
        {
            BitmapSource source;
            if (!pictures.TryGetValue(pose, out source))
            {
                source = Art.Pose(pose);
                pictures[pose] = source;
            }
            return source;
        }
        private static double Wave(double t) { return Math.Sin(t * Math.PI * 2); }
        private static FormattedText Text(string content, double size, Brush color, double dpi)
        {
            return new FormattedText(content, CultureInfo.CurrentUICulture, FlowDirection.LeftToRight, Body, size, color, dpi);
        }

        protected override void OnRender(DrawingContext dc)
        {
            base.OnRender(dc);
            if (ActualWidth < 1 || ActualHeight < 1) return;
            double s = catSize, cx = ActualWidth / 2, floor = ActualHeight - s * .08;
            if (driving)
            {
                double carTop = DriveDrawing.Draw(dc, Picture("drive"), cx, floor, catSize, right,
                    state == MotionState.Cruise || state == MotionState.Reverse, reversing, phase, flash, wheelAngle);
                if (!String.IsNullOrWhiteSpace(message)) DrawBubble(dc, cx, Math.Max(3, carTop - 41));
                return;
            }
            if (state == MotionState.Boxes)
            {
                double top = BoxDrawing.Draw(dc, ActualWidth, floor, s, time,
                    Picture("sit"), hidingBox, wrongBox, wrongAge);
                if (!String.IsNullOrWhiteSpace(message)) DrawBubble(dc, cx, Math.Max(3, top - 56));
                return;
            }
            string pose = "sit";
            double h = 1.0, lift = 0, tilt = 0, breath = .006 * Wave(phase * .33);
            double walkRate = state == MotionState.Walk ? 3.2 : 5.2;
            bool walk = state == MotionState.Walk || state == MotionState.Chase || (state == MotionState.Yarn && time > .42 && pounceAt < 0);
            if (walk)
            {
                pose = ((int)(time * walkRate * 2) % 2 == 0) ? "walk1" : "walk2";
                h = .80;
                lift = Math.Abs(Wave(time * walkRate)) * .025;
            }
            else
            {
                switch (state)
                {
                    case MotionState.Yarn:
                        pose = "pounce"; h = .73;
                        if (pounceAt >= 0) lift = .13 * Math.Sin(Math.Min(1, (time - pounceAt) / .46) * Math.PI);
                        break;
                    case MotionState.Carry: pose = "carry"; tilt = 4.5 * Wave(time * .70); lift = .045; break;
                    case MotionState.Groom: pose = "groom"; h = .9; tilt = 3 * Wave(time * 1.3); break;
                    case MotionState.Doze:
                    case MotionState.Sleep: pose = "sleep"; h = .55; breath = .015 * Wave(phase * .27); break;
                    case MotionState.Eat: pose = "eat"; h = .78; tilt = 2.1 * Wave(time * 2); break;
                    case MotionState.Pet: pose = "pet"; h = .97; tilt = 2 * Wave(time * .8); break;
                    case MotionState.Focus: breath = .008 * Wave(phase * .25); break;
                }
            }
            var image = Picture(pose);
            if (image == null) return;
            double aspect = image.PixelWidth / (double)Math.Max(1, image.PixelHeight);
            double imageH = Math.Min(s * h, s * 1.67 / aspect);
            double imageW = imageH * aspect * (1 - breath * .32);
            imageH *= 1 + breath;
            double baseY = floor - s * lift;
            dc.PushOpacity(.14);
            dc.DrawEllipse(Shadow, null, new Point(cx, floor + 1), Math.Min(imageW * .35, s * .46), s * .025);
            dc.Pop();
            dc.PushTransform(new RotateTransform(tilt, cx, baseY - imageH * .35));
            bool mirror = !right && (walk || pose == "pounce");
            if (mirror) dc.PushTransform(new ScaleTransform(-1, 1, cx, baseY));
            dc.DrawImage(image, new Rect(cx - imageW / 2, baseY - imageH, imageW, imageH));
            if (mirror) dc.Pop();
            dc.Pop();

            if (state == MotionState.Pet) DrawHearts(dc, cx + imageW * .24, baseY - imageH * .82);
            if (state == MotionState.Eat) DrawMeal(dc, cx + Math.Min(imageW * .35, s * .46), floor - 2, s / 160);
            if (state == MotionState.Sleep || state == MotionState.Doze) DrawDream(dc, cx + imageW * .25, baseY - imageH * .86);
            if (!String.IsNullOrWhiteSpace(message)) DrawBubble(dc, cx, Math.Max(3, baseY - imageH - 43));
        }

        private void DrawBubble(DrawingContext dc, double centerX, double top)
        {
            double limit = ActualWidth - 28;
            double dpi = VisualTreeHelper.GetDpi(this).PixelsPerDip;
            if (bubbleText == null || textCache != message || cachedWidth != limit || cachedDpi != dpi)
            {
                textCache = message; cachedWidth = limit; cachedDpi = dpi;
                bubbleText = Text(message, 12.5, Ink, dpi);
                bubbleText.MaxTextWidth = limit - 16;
                bubbleText.MaxLineCount = 1;
                bubbleText.Trimming = TextTrimming.CharacterEllipsis;
            }
            double w = Math.Min(limit, bubbleText.WidthIncludingTrailingWhitespace + 20), left = centerX - w / 2;
            var box = new Rect(left, top, w, 28);
            dc.DrawRoundedRectangle(Paper, BubbleOutline, box, 12, 12);
            dc.DrawEllipse(Paper, BubbleOutline, new Point(centerX - 10, top + 32), 2.8, 2.8);
            dc.DrawText(bubbleText, new Point(left + 10, top + (28 - bubbleText.Height) / 2));
        }

        private void DrawHearts(DrawingContext dc, double x, double y)
        {
            for (int i = 0; i < 3; i++)
            {
                double t = (time * .68 + i / 3.0) % 1;
                dc.PushOpacity(Math.Sin(t * Math.PI) * .94);
                dc.PushTransform(new TranslateTransform(x + Math.Sin(t * 5 + i) * 10 + i * 5, y - t * 28));
                dc.PushTransform(new ScaleTransform(.48 + t * .46, .48 + t * .46));
                dc.DrawGeometry(Pink, null, Heart);
                dc.Pop(); dc.Pop(); dc.Pop();
            }
        }

        private void DrawDream(DrawingContext dc, double x, double y)
        {
            double dpi = VisualTreeHelper.GetDpi(this).PixelsPerDip;
            if (largeZ == null || dreamDpi != dpi)
            {
                dreamDpi = dpi;
                largeZ = Text("z", 18, Ink, dpi);
                smallZ = Text("z", 12, Ink, dpi);
            }
            for (int i = 0; i < 2; i++)
            {
                double t = (time * .34 + i * .5) % 1;
                dc.PushOpacity(Math.Sin(t * Math.PI) * .8);
                dc.DrawText(i == 0 ? smallZ : largeZ, new Point(x + 12 * t, y - t * 19 - 5));
                dc.Pop();
            }
        }

        private static readonly Pen FineInk = FrozenPen(Ink, 1.4);
        private static readonly Geometry Bowl = Shape("M -18,-5 L 18,-5 15,4 Q 14,7 10,7 L -10,7 Q -15,7 -16,3 Z");
        private void DrawMeal(DrawingContext dc, double x, double y, double scale)
        {
            dc.PushTransform(new TranslateTransform(x, y));
            dc.PushTransform(new ScaleTransform(scale, scale));
            dc.DrawGeometry(Mint, FineInk, Bowl);
            dc.DrawEllipse(Cream, FineInk, new Point(0, -5), 18, 3.3);
            double bite = Math.Max(.25, 1 - time / 5);
            dc.PushTransform(new TranslateTransform(0, -8 + 1.4 * Wave(time)));
            dc.PushTransform(new ScaleTransform(bite, bite));
            dc.DrawGeometry(Peach, FineInk, Fish);
            dc.DrawEllipse(Ink, null, new Point(-7, -1), .95, .95);
            dc.Pop(); dc.Pop(); dc.Pop(); dc.Pop();
        }
    }

    internal sealed class ToyWindow : Window
    {
        private IntPtr handle;
        private readonly YarnDrawing drawing;
        public ToyWindow()
        {
            Title = "盖 · 毛线球";
            AllowsTransparency = true; WindowStyle = WindowStyle.None; ResizeMode = ResizeMode.NoResize;
            Background = Brushes.Transparent; ShowInTaskbar = false; ShowActivated = false;
            Focusable = false; IsHitTestVisible = false; WindowStartupLocation = WindowStartupLocation.Manual;
            drawing = new YarnDrawing();
            Content = drawing;
            SourceInitialized += delegate
            {
                handle = new WindowInteropHelper(this).Handle;
                OverlayNative.Configure(this, true);
            };
        }
        public void Place(double x, double y, double size, double angle)
        {
            if (Width != size) Width = Height = size;
            if (!IsVisible) Show();
            drawing.Angle = angle;
            drawing.InvalidateVisual();
            var source = PresentationSource.FromVisual(this);
            double dpi = source.CompositionTarget.TransformToDevice.M11;
            OverlayNative.Move(handle, x - size * dpi * .5, y - size * dpi * .5);
        }
    }

    internal sealed class YarnDrawing : FrameworkElement
    {
        public double Angle;
        private static readonly Brush Thread = PetDrawing.Solid("#EA9475");
        private static readonly Pen Outline = PetDrawing.FrozenPen(PetDrawing.Solid("#764D48"), 1.5),
            Fiber = PetDrawing.FrozenPen(PetDrawing.Solid("#B86553"), 1.25),
            Light = PetDrawing.FrozenPen(PetDrawing.Solid("#FFD5AB"), 1.3);
        private static readonly Geometry Fibers = PetDrawing.Shape("M 7,12 Q 14,12 25,21 M 6,15 Q 13,15 23,24 M 8,20 Q 13,20 18,26 M 9,8 Q 17,7 26,16 M 16,5 Q 16,9 22,10");
        private static readonly Geometry Highlights = PetDrawing.Shape("M 12,8 Q 18,8 23,12 M 7,17 Q 15,18 21,24");
        protected override void OnRender(DrawingContext dc)
        {
            dc.PushTransform(new ScaleTransform(ActualWidth / 32, ActualHeight / 32));
            dc.PushTransform(new RotateTransform(Angle, 16, 16));
            dc.DrawEllipse(Thread, Outline, new Point(16, 16), 11.6, 11.6);
            dc.DrawGeometry(null, Fiber, Fibers);
            dc.DrawGeometry(null, Light, Highlights);
            dc.Pop(); dc.Pop();
        }
    }
}
