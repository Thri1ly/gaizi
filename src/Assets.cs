using System;
using System.Collections.Generic;
using System.IO;
using System.Media;
using System.Reflection;
using System.Windows.Media.Imaging;

namespace Mistpaw
{
    internal static class Art
    {
        private static readonly Dictionary<string, BitmapSource> poses = new Dictionary<string, BitmapSource>();
        internal static Stream Resource(string name)
        {
            var stream = Assembly.GetExecutingAssembly().GetManifestResourceStream("Mistpaw." + name);
            if (stream == null) throw new FileNotFoundException("缺少内嵌素材 " + name);
            return stream;
        }
        internal static BitmapSource Pose(string name)
        {
            BitmapSource pose;
            if (poses.TryGetValue(name, out pose)) return pose;
            using (var stream = Resource(name + ".png"))
            {
                var image = new BitmapImage();
                image.BeginInit();
                image.CacheOption = BitmapCacheOption.OnLoad;
                image.StreamSource = stream;
                image.EndInit();
                image.Freeze();
                poses.Add(name, image);
                return image;
            }
        }
    }

    // Port of Tween.js v25.0.0 Easing.Bounce.Out. See licenses/tween.js-LICENSE.txt.
    internal static class Easing
    {
        public static double BounceOut(double amount)
        {
            amount = Math.Min(1, Math.Max(0, amount));
            if (amount < 1 / 2.75) return 7.5625 * amount * amount;
            if (amount < 2 / 2.75)
            {
                amount -= 1.5 / 2.75;
                return 7.5625 * amount * amount + 0.75;
            }
            if (amount < 2.5 / 2.75)
            {
                amount -= 2.25 / 2.75;
                return 7.5625 * amount * amount + 0.9375;
            }
            amount -= 2.625 / 2.75;
            return 7.5625 * amount * amount + 0.984375;
        }
    }

    internal sealed class PetSounds : IDisposable
    {
        private readonly Dictionary<string, SoundPlayer> players = new Dictionary<string, SoundPlayer>();
        public void Play(string action)
        {
            string key = action == "pet" || action == "feed" ? "purr" :
                         action == "focus-complete" ? "chime" : "trill";
            SoundPlayer player;
            if (!players.TryGetValue(key, out player))
            {
                player = new SoundPlayer(Art.Resource(key + ".wav"));
                player.Load();
                players.Add(key, player);
            }
            player.Play();
        }
        public void Dispose()
        {
            foreach (var player in players.Values)
            {
                player.Stop();
                var stream = player.Stream;
                player.Dispose();
                stream.Dispose();
            }
        }
    }
}
