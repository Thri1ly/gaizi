using System;
using System.Diagnostics;
using System.Windows;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Threading;
using Forms = System.Windows.Forms;
using PxPoint = System.Drawing.Point;
using PxRect = System.Drawing.Rectangle;

namespace Mistpaw
{
    internal enum MotionState { Sit, Walk, Groom, Doze, Sleep, Pet, Eat, Yarn, Chase, Carry, Focus, Boxes, DriveIdle, Cruise, Reverse }

    internal sealed class PetWindow : Window
    {
        public event Action<string> Command;
        public event Action MenuRequested;
        public bool IsSleeping { get { return state == MotionState.Sleep; } }

        private PetOptions options;
        private readonly PetDrawing portrait;
        private readonly Random random = new Random();
        private readonly Stopwatch clock = Stopwatch.StartNew();
        private readonly DispatcherTimer frames = new DispatcherTimer(DispatcherPriority.Render);
        private readonly DispatcherTimer singleClick = new DispatcherTimer(DispatcherPriority.Input);
        private ToyWindow toy;
        private ParkingBay bay;
        private DriveRoute road;
        private double roadTime, wheelAngle, flashAt = double.NegativeInfinity;
        private bool reversing;
        private IntPtr handle;
        private double x, y, dpi = 1, elapsed, lastTick, duration, nextIdle;
        private double targetX, targetY, ballOriginX, ballGroundY, ballX, ballY, catchTime, pounceTime;
        private int hidingBox, wrongBox = -1;
        private double wrongAt;
        private PxRect area;
        private MotionState state;
        private bool facesRight = true, chasingPointer, through, focused, pressed, dragged, secondClick, pendingClick;
        private PxPoint downSpot, clickSpot;
        private double downX, downY;
        private string bubble;
        private double bubbleUntil, nextBoundsCheck;

        public PetWindow(PetOptions options)
        {
            Title = "盖 · 桌宠";
            WindowStyle = WindowStyle.None;
            ResizeMode = ResizeMode.NoResize;
            AllowsTransparency = true;
            Background = Brushes.Transparent;
            ShowInTaskbar = false;
            ShowActivated = false;
            Focusable = false;
            WindowStartupLocation = WindowStartupLocation.Manual;
            portrait = new PetDrawing();
            Content = portrait;
            ApplyOptions(options);
            frames.Tick += Update;
            singleClick.Tick += delegate { FinishSingleClick(); };
            MouseLeftButtonDown += Press;
            MouseMove += Drag;
            MouseLeftButtonUp += Release;
            LostMouseCapture += delegate { if (pressed) CancelPress(); };
            MouseRightButtonUp += delegate(object sender, MouseButtonEventArgs e)
            {
                CancelPress();
                pendingClick = false;
                singleClick.Stop();
                if (state == MotionState.Boxes) { Idle(); Paint(); }
                if (MenuRequested != null) MenuRequested();
                e.Handled = true;
            };
            SourceInitialized += delegate
            {
                handle = new WindowInteropHelper(this).Handle;
                OverlayNative.Configure(this, through);
                RefreshScale();
                Rehome();
            };
            IsVisibleChanged += delegate
            {
                if (IsVisible)
                {
                    lastTick = clock.Elapsed.TotalSeconds;
                    frames.Start();
                }
                else
                {
                    frames.Stop();
                    CancelPress();
                    pendingClick = false;
                    singleClick.Stop();
                    if (toy != null) toy.Hide();
                    if (options.Driving) ParkDriving();
                    if (state == MotionState.Yarn || state == MotionState.Chase || state == MotionState.Boxes) Idle();
                }
            };
            Closed += delegate
            {
                frames.Stop();
                singleClick.Stop();
                if (toy != null) toy.Close();
                if (bay != null) bay.Close();
            };
            Idle();
        }

        public void ApplyOptions(PetOptions value)
        {
            bool modeChanged = options == null || options.Driving != value.Driving;
            bool resizeDrive = options != null && value.Driving && options.Size != value.Size;
            options = value;
            Topmost = value.Topmost;
            Width = Math.Max(215, value.Size * 1.80);
            Height = 44 + value.Size * 1.28;
            if (value.Driving)
            {
                var car = Art.Pose("drive");
                double carHeight = Math.Min(value.Size * 1.13, value.Size * 1.62 * car.PixelHeight / car.PixelWidth);
                Height = 45 + carHeight + FloorPadding;
            }
            if (toy != null) toy.Topmost = Topmost;
            if (bay != null) bay.Topmost = Topmost;
            if (modeChanged || resizeDrive)
            {
                CancelPress();
                pendingClick = secondClick = false;
                singleClick.Stop();
                facesRight = !value.Driving;
                ParkDriving();
            }
            if (!value.Roam && state == MotionState.Walk) Idle();
            if (!value.Bubbles) bubble = null;
            if (handle != IntPtr.Zero)
            {
                RefreshScale();
                ClampPosition();
            }
            Paint();
        }

        public void Tell(string text)
        {
            bubble = options.Bubbles ? text : null;
            bubbleUntil = clock.Elapsed.TotalSeconds + 3.0;
            Paint();
        }

        public void SetFocus(bool active)
        {
            focused = active;
            if (active && options.Driving) flashAt = double.NegativeInfinity;
            if (active) Change(MotionState.Focus, double.PositiveInfinity);
            else Idle();
            Paint();
        }

        public void Rehome()
        {
            if (options.Driving)
            {
                CancelPress(); singleClick.Stop(); pendingClick = secondClick = false;
                ParkDriving();
            }
            if (state == MotionState.Walk || state == MotionState.Yarn || state == MotionState.Chase || state == MotionState.Boxes)
                Idle();
            area = Forms.Screen.PrimaryScreen.WorkingArea;
            x = area.Right - Width * dpi / 2 - 16 * dpi;
            y = area.Bottom - (FloorPadding + 12) * dpi;
            ClampPosition();
        }

        public void SetClickThrough(bool enabled)
        {
            through = enabled;
            if (enabled)
            {
                if (options.Driving) ParkDriving();
                if (state == MotionState.Boxes) { Idle(); Paint(); }
                CancelPress();
                pendingClick = false;
                singleClick.Stop();
            }
            if (handle != IntPtr.Zero) OverlayNative.SetTransparent(handle, enabled);
        }

        public void Act(string action)
        {
            singleClick.Stop();
            pendingClick = false;
            if (options.Driving)
            {
                switch (action)
                {
                    case "flash":
                        flashAt = clock.Elapsed.TotalSeconds;
                        frames.Interval = TimeSpan.FromMilliseconds(32);
                        Tell("车灯亮两下，跟你打招呼。");
                        break;
                    case "cruise": case "reverse":
                        StartDriving(action == "reverse");
                        break;
                    case "park":
                        ParkDriving();
                        Tell("停好啦。");
                        break;
                }
                Paint();
                return;
            }
            switch (action)
            {
                case "pet":
                    Change(MotionState.Pet, 2.8);
                    Tell(new[] { "呼噜，呼噜……", "再摸摸耳朵。", "把脑袋交给你。" }[random.Next(3)]);
                    break;
                case "feed":
                    Change(MotionState.Eat, 4.2);
                    Tell("闻到了，小鱼干！");
                    break;
                case "yarn":
                    if (handle != IntPtr.Zero && IsVisible) LaunchBall();
                    break;
                case "boxes":
                    hidingBox = random.Next(3);
                    wrongBox = -1;
                    Change(MotionState.Boxes, double.PositiveInfinity);
                    Tell("哪只箱子里藏着猫？");
                    break;
                case "chase":
                    chasingPointer = false;
                    Change(MotionState.Chase, 12);
                    Tell("动动鼠标，让我追！");
                    break;
                case "sleep":
                    Change(MotionState.Sleep, double.PositiveInfinity);
                    Tell("我在这里眯一会儿。");
                    break;
                case "wake":
                    Idle();
                    Tell("醒啦。你在呀！");
                    break;
            }
            Paint();
        }

        private double FloorPadding { get { return options.Size * .08; } }
        private double LowX { get { return area.Left + Width * dpi / 2; } }
        private double HighX { get { return Math.Max(LowX, area.Right - Width * dpi / 2); } }
        private double LowY { get { return area.Top + (Height - FloorPadding) * dpi; } }
        private double HighY { get { return Math.Max(LowY, area.Bottom - FloorPadding * dpi); } }
        private static double Limit(double n, double low, double high) { return Math.Max(low, Math.Min(n, high)); }
        private void RefreshScale()
        {
            var source = PresentationSource.FromVisual(this);
            if (source != null && source.CompositionTarget != null)
                dpi = source.CompositionTarget.TransformToDevice.M11;
        }

        private void ClampPosition()
        {
            if (handle == IntPtr.Zero || area.IsEmpty) return;
            x = Limit(x, LowX, HighX);
            y = Limit(y, LowY, HighY);
            OverlayNative.Move(handle, x - Width * dpi / 2, y - (Height - FloorPadding) * dpi);
        }

        private void Change(MotionState next, double seconds)
        {
            if (state == MotionState.Yarn && next != MotionState.Yarn && toy != null) toy.Hide();
            if (state == MotionState.Reverse && next != MotionState.Reverse && bay != null) bay.Hide();
            if (next != MotionState.Cruise && next != MotionState.Reverse) { road = null; reversing = false; }
            state = next;
            elapsed = 0;
            duration = seconds;
            frames.Interval = TimeSpan.FromMilliseconds(next == MotionState.DriveIdle || next == MotionState.Sit || next == MotionState.Sleep ||
                next == MotionState.Doze || next == MotionState.Focus ? 100 : 32);
        }

        private void Idle()
        {
            if (focused) { Change(MotionState.Focus, double.PositiveInfinity); return; }
            if (options.Driving) { Change(MotionState.DriveIdle, double.PositiveInfinity); return; }
            Change(MotionState.Sit, double.PositiveInfinity);
            double[] waits = { 18, 10, 5 };
            nextIdle = waits[Math.Max(0, Math.Min(2, options.Activity))] * (.85 + random.NextDouble() * .7);
        }

        private void ChooseIdleActivity()
        {
            int choice = random.Next(options.Roam ? 5 : 2);
            if (choice == 0) Change(MotionState.Groom, 3.4);
            else if (choice == 1) Change(MotionState.Doze, 7 + random.Next(8));
            else
            {
                double roomLeft = x - LowX, roomRight = HighX - x;
                bool right = roomLeft < 50 * dpi || (roomRight > 50 * dpi && random.Next(2) == 0);
                targetX = Limit(x + (right ? 1 : -1) * (75 + random.Next(195)) * dpi, LowX, HighX);
                targetY = y;
                Change(MotionState.Walk, 5.0);
            }
        }

        private bool Approach(double destX, double destY, double pixelsPerSecond, double dt)
        {
            destX = Limit(destX, LowX, HighX);
            destY = Limit(destY, LowY, HighY);
            double dx = destX - x, dy = destY - y;
            double distance = Math.Sqrt(dx * dx + dy * dy);
            if (distance <= 2 * dpi) return true;
            if (Math.Abs(dx) > 2 * dpi) facesRight = dx > 0;
            double step = Math.Min(1, pixelsPerSecond * dpi * dt / distance);
            x += dx * step;
            y += dy * step;
            ClampPosition();
            return step >= 1;
        }

        private void LaunchBall()
        {
            Change(MotionState.Yarn, 10);
            bool right = (HighX - x >= x - LowX);
            double direction = right ? 1 : -1;
            targetX = Limit(x + direction * (options.Size * 1.35 + 35) * dpi, LowX, HighX);
            targetY = y;
            facesRight = right;
            ballOriginX = x + direction * options.Size * .30 * dpi;
            ballGroundY = y - options.Size * .065 * dpi;
            ballX = ballOriginX;
            ballY = ballGroundY;
            catchTime = -1;
            pounceTime = -1;
            if (toy == null)
            {
                toy = new ToyWindow();
                toy.Owner = this;
            }
            toy.Topmost = Topmost;
            toy.Place(ballX, ballY, options.Size * .23, 0);
            Tell("这团毛线会跑！");
        }

        private void BallStep(double dt)
        {
            double t = Math.Min(1, elapsed / 1.15);
            double height = options.Size * dpi * .70;
            ballX = ballOriginX + (targetX - ballOriginX) * (1 - (1 - t) * (1 - t));
            double arc = t < .23 ? Math.Sin(t / .23 * Math.PI * .5) : 1 - Easing.BounceOut((t - .23) / .77);
            ballY = ballGroundY - height * arc;
            if (catchTime < 0)
            {
                toy.Place(ballX, ballY, options.Size * .23, (facesRight ? 1 : -1) * t * 300);
                if (elapsed <= .42) return;
                if (pounceTime < 0 && Math.Abs(targetX - x) < options.Size * dpi * .51)
                    pounceTime = elapsed;
                double speed = (135 + 65 * options.Activity) * (pounceTime < 0 ? 1 : 1.36);
                if (Approach(targetX, targetY, speed, dt) && t >= 1)
                {
                    catchTime = elapsed;
                    toy.Hide();
                    Tell("逮到啦！");
                }
            }
            else if (elapsed - catchTime > .85) Idle();
        }

        private void ParkDriving()
        {
            flashAt = double.NegativeInfinity;
            bubble = null;
            Idle();
        }

        private void StartDriving(bool park)
        {
            if (handle == IntPtr.Zero || !IsVisible) return;
            area = Forms.Screen.FromPoint(new PxPoint((int)x, (int)y - 1)).WorkingArea;
            RefreshScale();
            ClampPosition();
            var bounds = new Rect(new Point(LowX, LowY), new Point(HighX, HighY));
            var start = new Point(x, y);
            roadTime = wheelAngle = 0; reversing = false;
            Change(park ? MotionState.Reverse : MotionState.Cruise, double.PositiveInfinity);
            if (park)
            {
                road = DriveRoute.PullIn(start, bounds, options.Size * dpi, out facesRight);
                if (bay == null) { bay = new ParkingBay(); bay.Owner = this; }
                bay.Topmost = Topmost;
                bay.Place(road.Destination, options.Size);
                Tell("看好车位，准备倒车。");
            }
            else
            {
                road = DriveRoute.Lap(start, bounds, (235 + options.Activity * 65) * dpi);
                Tell("出发，绕屏幕一圈！");
            }
        }

        private void DriveStep(double dt)
        {
            if (road == null) return;
            roadTime = Math.Min(road.Duration, roadTime + dt);
            double heading;
            Point point = road.PositionAt(roadTime, out heading, out reversing);
            double travelled = (point - new Point(x, y)).Length;
            double tireRadius = options.Size * 1.62 * .088 * dpi;
            wheelAngle = (wheelAngle + (reversing ? 1 : -1) * travelled / tireRadius * 180 / Math.PI) % 360;
            if (state == MotionState.Cruise && Math.Abs(heading) > .001) facesRight = heading > 0;
            x = point.X; y = point.Y;
            ClampPosition();
            if (roadTime >= road.Duration)
            {
                bool parked = state == MotionState.Reverse;
                Idle();
                Tell(parked ? "停进去了！" : "绕完一圈，回到上路点啦。");
            }
        }

        private void Update(object sender, EventArgs e)
        {
            double now = clock.Elapsed.TotalSeconds;
            double delta = Math.Max(0, now - lastTick);
            double dt = Math.Min(.09, delta);
            lastTick = now;
            if (handle == IntPtr.Zero) return;
            if (now > nextBoundsCheck)
            {
                nextBoundsCheck = now + 2.0;
                var currentArea = Forms.Screen.FromPoint(new PxPoint((int)x, (int)y - 1)).WorkingArea;
                if (currentArea != area)
                {
                    if (options.Driving) ParkDriving();
                    area = currentArea;
                    RefreshScale();
                    ClampPosition();
                }
            }
            if (pressed && !dragged) { Paint(); return; }
            if (options.Driving && now - flashAt >= .90 && (state == MotionState.DriveIdle || state == MotionState.Focus) &&
                frames.Interval.TotalMilliseconds < 100) frames.Interval = TimeSpan.FromMilliseconds(100);
            elapsed += delta;
            if (elapsed >= duration) Idle();
            switch (state)
            {
                case MotionState.Sit:
                    if (elapsed >= nextIdle) ChooseIdleActivity();
                    break;
                case MotionState.Walk:
                    if (Approach(targetX, targetY, 64 + 24 * options.Activity, dt)) Idle();
                    break;
                case MotionState.Yarn:
                    BallStep(dt);
                    break;
                case MotionState.Cruise: case MotionState.Reverse:
                    DriveStep(dt);
                    break;
                case MotionState.Chase:
                    var pointer = Forms.Cursor.Position;
                    double gap = options.Size * .40 * dpi;
                    double dx = pointer.X - x;
                    // Stop to one side of the pointer so the object being pointed to remains clickable.
                    targetX = Math.Abs(dx) < gap ? x : pointer.X - Math.Sign(dx) * gap;
                    targetY = pointer.Y + options.Size * .42 * dpi;
                    chasingPointer = area.Contains(pointer) && !Approach(targetX, targetY, 215 + options.Activity * 60, dt);
                    break;
            }
            Paint();
        }

        private void Paint()
        {
            if (portrait == null) return;
            double now = clock.Elapsed.TotalSeconds;
            portrait.SetBoxes(hidingBox, wrongBox, elapsed - wrongAt);
            portrait.SetDrive(options.Driving, reversing, DriveDrawing.FlashIntensity(now - flashAt), wheelAngle);
            portrait.DrawFrame(state == MotionState.Chase && !chasingPointer ? MotionState.Sit : state,
                elapsed, now, facesRight, options.Size,
                options.Bubbles && now < bubbleUntil ? bubble : null, pounceTime);
        }

        private void Press(object sender, MouseButtonEventArgs e)
        {
            if (through) return;
            if (state == MotionState.Boxes)
            {
                singleClick.Stop();
                pendingClick = false;
                int guess = portrait.BoxAt(e.GetPosition(portrait));
                if (guess == hidingBox)
                {
                    Change(MotionState.Pet, 2.8);
                    Tell("被你发现啦！");
                }
                else if (guess >= 0)
                {
                    wrongBox = guess;
                    wrongAt = elapsed;
                    Tell("是团废纸。再找找？");
                }
                e.Handled = true;
                return;
            }
            downSpot = Forms.Cursor.Position;
            secondClick = pendingClick &&
                Math.Abs(downSpot.X - clickSpot.X) <= Forms.SystemInformation.DoubleClickSize.Width &&
                Math.Abs(downSpot.Y - clickSpot.Y) <= Forms.SystemInformation.DoubleClickSize.Height;
            if (pendingClick && !secondClick) FinishSingleClick();
            singleClick.Stop();
            pendingClick = false;
            pressed = true;
            dragged = false;
            downX = x;
            downY = y;
            CaptureMouse();
            e.Handled = true;
        }

        private void Drag(object sender, MouseEventArgs e)
        {
            if (!pressed) return;
            var pointer = Forms.Cursor.Position;
            int dx = pointer.X - downSpot.X, dy = pointer.Y - downSpot.Y;
            if (!dragged)
            {
                if (Math.Abs(dx) < Forms.SystemInformation.DragSize.Width / 2 &&
                    Math.Abs(dy) < Forms.SystemInformation.DragSize.Height / 2) return;
                dragged = true;
                if (options.Driving) { ParkDriving(); Tell("把车放到这里。"); }
                else { Change(MotionState.Carry, double.PositiveInfinity); Tell("抱稳我呀。"); }
            }
            area = Forms.Screen.FromPoint(pointer).WorkingArea;
            RefreshScale();
            x = downX + dx;
            y = downY + dy;
            ClampPosition();
            e.Handled = true;
        }

        private void Release(object sender, MouseButtonEventArgs e)
        {
            if (!pressed) return;
            bool wasDragged = dragged;
            CancelPress();
            if (wasDragged) { e.Handled = true; return; }
            if (secondClick)
            {
                if (Command != null) Command(options.Driving ? "cruise" : "yarn");
            }
            else
            {
                clickSpot = Forms.Cursor.Position;
                pendingClick = true;
                singleClick.Interval = TimeSpan.FromMilliseconds(Forms.SystemInformation.DoubleClickTime);
                singleClick.Start();
            }
            e.Handled = true;
        }

        private void CancelPress()
        {
            bool wasDragged = dragged;
            pressed = dragged = false;
            if (IsMouseCaptured) ReleaseMouseCapture();
            if (wasDragged) { Idle(); Paint(); }
        }

        private void FinishSingleClick()
        {
            singleClick.Stop();
            if (!pendingClick) return;
            pendingClick = false;
            if (Command != null) Command(options.Driving ? "flash" : "pet");
        }
    }
}
