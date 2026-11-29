using System;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace Mistpaw
{
    // Each cardboard box is drawn in an 80 x 76 coordinate system, resting on y=69.
    internal static class BoxDrawing
    {
        private static readonly Brush Card = PetDrawing.Solid("#DAA36E"), Lid = PetDrawing.Solid("#F4C795"),
            Side = PetDrawing.Solid("#BC8359"), Slot = PetDrawing.Solid("#61483F"),
            Tape = PetDrawing.Solid("#F4DBC0"), Stamp = PetDrawing.Solid("#496D61"),
            Paper = PetDrawing.Solid("#F6F0D9"), Shadow = PetDrawing.Solid("#41443D");
        private static readonly Pen Edge = PetDrawing.FrozenPen(Slot, 1.8),
            Mark = PetDrawing.FrozenPen(Stamp, 1.9), Crease = PetDrawing.FrozenPen(Side, 1.2);
        private static readonly Geometry Front = PetDrawing.Shape("M 5,30 L 65,32 64,67 8,65 Z");
        private static readonly Geometry SidePlane = PetDrawing.Shape("M 65,32 L 75,25 73,60 64,67 Z");
        private static readonly Geometry Inner = PetDrawing.Shape("M 4,29 L 15,21 74,23 63,32 Z");
        private static readonly Geometry LeftLid = PetDrawing.Shape("M 4,30 L 14,19 38,21 31,31 Z"),
            RightLid = PetDrawing.Shape("M 46,31 L 53,21 75,23 65,32 Z");
        private static readonly Geometry Label = PetDrawing.Shape("M 15,31 L 22,31 22,43 19,41 15,43 Z");
        private static readonly Geometry Leaf = PetDrawing.Shape("M 29,57 Q 33,50 42,43 M 33,53 Q 24,52 28,46 Q 34,46 33,53 M 37,49 Q 39,41 44,42 Q 45,47 37,49");
        private static readonly Geometry Fish = PetDrawing.Shape("M 25,51 Q 32,43 40,49 L 46,46 45,55 40,52 Q 32,59 25,51 Z");
        private static readonly Geometry Star = PetDrawing.Shape("M 36,42 L 38,47 44,47 40,51 41,57 36,54 30,57 31,51 27,47 33,47 Z");
        private static readonly Geometry Scrap = PetDrawing.Shape("M -8,-1 L -6,-7 2,-9 8,-5 10,2 5,8 -1,9 -8,5 Z");
        private static readonly Geometry Wrinkles = PetDrawing.Shape("M -6,-4 L -2,0 1,-5 M -2,0 L 4,2 2,7 M 4,2 L 8,0");

        private static double Cell(double width, double size) { return Math.Min((width - 12) / 3, size * .62); }
        private static double Left(double width, double cell, int i) { return width * .5 + (i - 1.5) * cell; }
        public static int Hit(Point point, double width, double floor, double size)
        {
            double cell = Cell(width, size), scale = cell / 80;
            for (int i = 0; i < 3; i++)
            {
                // Also accept a tap on an ear or a bouncing paper scrap above its box.
                var hit = new Rect(Left(width, cell, i), floor - cell * .95, cell, 80 * scale);
                if (hit.Contains(point)) return i;
            }
            return -1;
        }
        public static double Draw(DrawingContext dc, double width, double floor, double size, double time,
            BitmapSource cat, int hidden, int wrong, double wrongAge)
        {
            double cell = Cell(width, size), scale = cell / 80;
            for (int i = 0; i < 3; i++)
            {
                dc.PushTransform(new TranslateTransform(Left(width, cell, i), floor - 69 * scale));
                dc.PushTransform(new ScaleTransform(scale, scale));
                dc.PushOpacity(.16);
                dc.DrawEllipse(Shadow, null, new Point(40, 68), 32, 3);
                dc.Pop();
                double shake = i == wrong && wrongAge < .58 && wrongAge >= 0 ?
                    (1 - wrongAge / .58) * 6 * Math.Sin(wrongAge * 38) : 0;
                dc.PushTransform(new RotateTransform(shake, 40, 65));
                dc.DrawGeometry(Slot, Edge, Inner);
                if (i == hidden)
                {
                    // The lid conceals the rest of the actual portrait; only the tufted ear tips clear the rim.
                    double cycle = (time + 1.8) % 3.5;
                    double peek = cycle < 1.0 ? Math.Sin(cycle * Math.PI) : 0;
                    if (peek > 0 && cat != null)
                    {
                        double imageW = 34, h = imageW * cat.PixelHeight / (double)cat.PixelWidth;
                        dc.PushClip(new RectangleGeometry(new Rect(18, 0, 45, 24)));
                        dc.DrawImage(cat, new Rect(22, 24 - 14 * peek, imageW, h));
                        dc.Pop();
                    }
                }
                if (i == wrong && wrongAge >= 0 && wrongAge < 1.05)
                {
                    double jump = Math.Sin(wrongAge / 1.05 * Math.PI);
                    dc.PushTransform(new TranslateTransform(41, 27 - 31 * jump));
                    dc.PushTransform(new RotateTransform(35 * jump));
                    dc.DrawGeometry(Paper, Edge, Scrap);
                    dc.DrawGeometry(null, Crease, Wrinkles);
                    dc.Pop(); dc.Pop();
                }
                dc.DrawGeometry(Card, Edge, Front);
                dc.DrawGeometry(Side, Edge, SidePlane);
                dc.DrawGeometry(Lid, Edge, LeftLid); dc.DrawGeometry(Lid, Edge, RightLid);
                dc.DrawGeometry(Tape, null, Label);
                dc.DrawGeometry(null, Mark, i == 0 ? Leaf : i == 1 ? Fish : Star);
                dc.DrawLine(Crease, new Point(51, 58), new Point(58, 58));
                dc.DrawLine(Crease, new Point(51, 61), new Point(56, 61));
                dc.Pop(); dc.Pop(); dc.Pop();
            }
            return floor - 52 * scale;
        }
    }
}
