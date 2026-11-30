using System;
using System.Windows;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace Mistpaw
{
    // Coordinates describe the point midway between the wheels, in screen pixels.
    internal sealed class DriveRoute
    {
        private readonly Point[] stops;
        private readonly double[] lengths;
        private readonly double total;
        private readonly bool parking;
        public readonly double Duration;
        public Point Destination { get { return stops[stops.Length - 1]; } }

        private DriveRoute(Point[] points, bool parking, double pixelsPerSecond)
        {
            this.parking = parking;
            stops = points;
            lengths = new double[points.Length - 1];
            for (int i = 0; i < lengths.Length; i++) {
                lengths[i] = (points[i + 1] - points[i]).Length;
                total += lengths[i];
            }
            Duration = parking ? 3.4 : Math.Max(1.0, Math.Min(22.0, total / pixelsPerSecond));
        }

        public static DriveRoute Lap(Point start, Rect road, double speed)
        {
            Point[] corners = { road.TopLeft, road.TopRight, road.BottomRight, road.BottomLeft };
            Point[] entrances = { new Point(start.X, road.Top), new Point(road.Right, start.Y),
                new Point(start.X, road.Bottom), new Point(road.Left, start.Y) };
            int side = 0;
            for (int i = 1; i < 4; i++)
                if ((start - entrances[i]).LengthSquared < (start - entrances[side]).LengthSquared) side = i;
            Point[] points = new Point[7];
            points[0] = start;
            points[1] = points[6] = entrances[side];
            for (int i = 0; i < 4; i++) points[2 + i] = corners[(side + i + 1) % 4];
            return new DriveRoute(points, false, speed);
        }

        public static DriveRoute PullIn(Point start, Rect road, double size, out bool facingRight)
        {
            facingRight = road.Right - start.X >= start.X - road.Left;
            double horizontal = facingRight ? road.Right - start.X : road.Left - start.X;
            double vertical = road.Bottom - start.Y >= start.Y - road.Top ? road.Bottom - start.Y : road.Top - start.Y;
            double advance = Math.Sign(horizontal) * Math.Min(Math.Abs(horizontal), size * .98);
            double offset = Math.Sign(vertical) * Math.Min(Math.Abs(vertical), size * .35);
            Point forward = new Point(start.X + advance, start.Y);
            Point turn = new Point(start.X + advance * .50, start.Y + offset);
            Point bay = new Point(start.X + advance * .10, start.Y + offset);
            return new DriveRoute(new[] { start, forward, turn, bay }, true, 1);
        }

        public Point PositionAt(double seconds, out double headingX, out bool reversing)
        {
            double progress = Math.Max(0, Math.Min(1, seconds / Duration));
            double distance = progress * total;
            for (int i = 0; i < lengths.Length; i++) {
                double length = lengths[i];
                if (distance <= length && length > .0001) {
                    double portion = distance / length;
                    if (parking) portion = portion * portion * (3 - 2 * portion);
                    Vector segment = stops[i + 1] - stops[i];
                    headingX = segment.X;
                    reversing = parking && i != 0;
                    return stops[i] + portion * segment;
                }
                distance -= length;
            }
            headingX = 0; reversing = parking;
            return Destination;
        }
    }

    internal static class DriveDrawing
    {
        private static readonly Brush Haze = PetDrawing.Solid("#FFE591");
        private static readonly Brush Lamp = PetDrawing.Solid("#FFFBD5");
        public static double FlashIntensity(double age)
        {
            if (age < 0 || age >= .90) return 0;
            double t = age < .45 ? age : age - .45;
            return t >= .30 ? 0 : Math.Sin(t / .30 * Math.PI);
        }
        public static double Draw(DrawingContext dc, BitmapSource image, double cx, double floor, int size,
            bool facesRight, bool rolling, bool reversing, double phase, double flash, double wheelAngle)
        {
            double w = Math.Min(size * 1.62, size * 1.13 * image.PixelWidth / image.PixelHeight);
            double h = w * image.PixelHeight / image.PixelWidth;
            double bob = rolling ? .75 * Math.Sin(phase * 15) : .30 * Math.Sin(phase * 3);
            var body = new Rect(cx - w / 2, floor - h + bob, w, h);
            if (facesRight) dc.PushTransform(new ScaleTransform(-1, 1, cx, floor));
            dc.DrawImage(image, body);
            if (rolling) {
                Wheel(dc, image, body, .182, wheelAngle);
                Wheel(dc, image, body, .793, wheelAngle);
            }
            if (flash > 0) {
                double x = body.Left + w * .07, y = body.Top + h * .61;
                dc.PushOpacity(.45 * flash);
                var beam = new StreamGeometry();
                using (var pen = beam.Open()) {
                    pen.BeginFigure(new Point(x, y), true, true);
                    pen.LineTo(new Point(body.Left - w * .048, y - h * .05), true, false);
                    pen.LineTo(new Point(body.Left - w * .048, y + h * .05), true, false);
                }
                dc.DrawGeometry(Haze, null, beam);
                dc.Pop();
                dc.PushOpacity(flash);
                dc.DrawEllipse(Haze, null, new Point(x, y), w * .031, h * .032);
                dc.DrawEllipse(Lamp, null, new Point(x, y), w * .017, h * .021);
                dc.Pop();
            }
            if (reversing) {
                dc.PushOpacity(.80);
                dc.DrawEllipse(Lamp, null, new Point(body.Left + w * .95, body.Top + h * .54), w * .016, h * .018);
                dc.Pop();
            }
            if (facesRight) dc.Pop();
            return body.Top;
        }
        private static void Wheel(DrawingContext dc, BitmapSource image, Rect body, double horizontal, double angle)
        {
            var hub = new Point(body.Left + body.Width * horizontal, body.Top + body.Height * .815);
            double radius = body.Width * .065;
            dc.PushClip(new EllipseGeometry(hub, radius, radius));
            dc.PushTransform(new RotateTransform(angle, hub.X, hub.Y));
            dc.DrawImage(image, body);
            dc.Pop(); dc.Pop();
        }
    }

    internal sealed class ParkingBay : Window
    {
        private readonly BayMark mark = new BayMark();
        public ParkingBay()
        {
            Title = "盖 · 停车位";
            WindowStyle = WindowStyle.None; ResizeMode = ResizeMode.NoResize;
            AllowsTransparency = true; Background = Brushes.Transparent; ShowInTaskbar = false;
            ShowActivated = false; Focusable = false; IsHitTestVisible = false;
            WindowStartupLocation = WindowStartupLocation.Manual;
            Content = mark;
            SourceInitialized += delegate { OverlayNative.Configure(this, true); };
        }
        public void Place(Point feet, double size)
        {
            Width = 1.78 * size; Height = .17 * size;
            if (!IsVisible) Show();
            var source = PresentationSource.FromVisual(this);
            double dpi = source.CompositionTarget.TransformToDevice.M11;
            OverlayNative.Move(new WindowInteropHelper(this).Handle, feet.X - Width * dpi / 2, feet.Y - Height * dpi * .64);
        }

        private sealed class BayMark : FrameworkElement
        {
            private static readonly Brush Fill = PetDrawing.Solid("#304A42");
            private static readonly Brush Stripe = PetDrawing.Solid("#FFF1BB");
            private static readonly Pen Outline = PetDrawing.FrozenPen(Stripe, 1.6);
            private static readonly Typeface Font = new Typeface("Segoe UI");
            protected override void OnRender(DrawingContext dc)
            {
                double w = ActualWidth, h = ActualHeight;
                if (w < 8 || h < 6) return;
                dc.PushOpacity(.70);
                dc.DrawRoundedRectangle(Fill, Outline, new Rect(2, 2, w - 4, h - 4), 4, 4);
                dc.Pop();
                for (double x = w * .19; x < w * .95; x += h * .85)
                    dc.DrawLine(Outline, new Point(x, h * .75), new Point(x + h * .38, h * .75));
                var p = new FormattedText("P", System.Globalization.CultureInfo.InvariantCulture, FlowDirection.LeftToRight,
                    Font, Math.Max(9, h * .66), Stripe, VisualTreeHelper.GetDpi(this).PixelsPerDip);
                dc.DrawText(p, new Point(h * .45, (h - p.Height) / 2));
            }
        }
    }
}
