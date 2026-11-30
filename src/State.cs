using System;
using System.Globalization;
using System.IO;
using System.Text;
using System.Xml;
using System.Xml.Serialization;

namespace Mistpaw
{
    public sealed class PetOptions
    {
        public const string DefaultName = "盖";
        public string Name { get; set; }
        public int Size { get; set; }
        public bool Roam { get; set; }
        public bool Driving { get; set; }
        public int Activity { get; set; }
        public bool Bubbles { get; set; }
        public bool Sound { get; set; }
        public bool Topmost { get; set; }
        public int FocusMinutes { get; set; }

        public PetOptions()
        {
            Name = DefaultName;
            Size = 160;
            Roam = Bubbles = Topmost = true;
            Activity = 1;
            FocusMinutes = 25;
        }
        public PetOptions Copy() { return (PetOptions)MemberwiseClone(); }
        public void Normalize()
        {
            var characters = new StringBuilder();
            string input = Name ?? "";
            for (int i = 0; i < input.Length; i++)
            {
                char c = input[i];
                if (i + 1 < input.Length && Char.IsSurrogatePair(c, input[i + 1]))
                    characters.Append(c).Append(input[++i]);
                else if (XmlConvert.IsXmlChar(c) && !char.IsControl(c))
                    characters.Append(c);
            }
            string clean = characters.ToString().Trim();
            var info = new StringInfo(clean);
            Name = clean.Length == 0 ? DefaultName : info.SubstringByTextElements(0, Math.Min(18, info.LengthInTextElements));
            Size = Math.Min(260, Math.Max(100, Size));
            FocusMinutes = Math.Min(180, Math.Max(1, FocusMinutes));
            Activity = Math.Min(2, Math.Max(0, Activity));
        }
    }

    public sealed class CatJournal
    {
        public int Pets { get; set; }
        public int Feeds { get; set; }
        public int Games { get; set; }
        public int FocusSessions { get; set; }
        public DateTime LastFeedUtc { get; set; }
        [XmlIgnore]
        public string LastFeedText
        {
            get
            {
                return LastFeedUtc == DateTime.MinValue ? "还没喂过小鱼" :
                    LastFeedUtc.ToLocalTime().ToString("yyyy/MM/dd  HH:mm", CultureInfo.InvariantCulture);
            }
        }
        public void Record(string action, DateTime utc)
        {
            switch (action)
            {
                case "pet": if (Pets < Int32.MaxValue) Pets++; break;
                case "feed":
                    if (Feeds < Int32.MaxValue) Feeds++;
                    LastFeedUtc = utc;
                    break;
                case "yarn": case "chase": case "boxes": case "cruise": case "reverse":
                    if (Games < Int32.MaxValue) Games++;
                    break;
                case "focus-complete": if (FocusSessions < Int32.MaxValue) FocusSessions++; break;
            }
        }
    }

    public sealed class CatState
    {
        public int Version { get; set; }
        public PetOptions Options { get; set; }
        public CatJournal Journal { get; set; }
        public CatState() { Options = new PetOptions(); Journal = new CatJournal(); }
    }

    internal sealed class StateStore
    {
        private const int CurrentVersion = 2;
        private readonly string path;
        private readonly XmlSerializer serializer = new XmlSerializer(typeof(CatState));
        private bool preserveBackup;
        public StateStore(string directory) { path = Path.Combine(directory, "state.xml"); }
        public CatState Load(out bool recovered, out bool migrated)
        {
            recovered = false;
            migrated = false;
            foreach (string candidate in new[] { path, path + ".bak" })
            {
                if (!File.Exists(candidate)) continue;
                try
                {
                    var limits = new XmlReaderSettings { DtdProcessing = DtdProcessing.Prohibit, MaxCharactersInDocument = 65536, XmlResolver = null };
                    using (var file = File.OpenRead(candidate))
                    using (var reader = XmlReader.Create(file, limits))
                    {
                        var result = (CatState)serializer.Deserialize(reader);
                        if (result.Options == null) result.Options = new PetOptions();
                        if (result.Journal == null) result.Journal = new CatJournal();
                        result.Options.Normalize();
                        recovered = candidate != path;
                        preserveBackup = recovered;
                        if (result.Version < CurrentVersion)
                        {
                            if (result.Options.Name == "雾爪") result.Options.Name = PetOptions.DefaultName;
                            result.Version = CurrentVersion;
                            migrated = true;
                        }
                        return result;
                    }
                }
                catch (InvalidOperationException) { recovered = true; }
                catch (XmlException) { recovered = true; }
                catch (IOException) { recovered = true; }
                catch (UnauthorizedAccessException) { recovered = true; }
            }
            return new CatState { Version = CurrentVersion };
        }
        public void Save(CatState state)
        {
            Directory.CreateDirectory(Path.GetDirectoryName(path));
            string stage = path + "." + Guid.NewGuid().ToString("N") + ".tmp";
            try
            {
                using (var file = new FileStream(stage, FileMode.CreateNew, FileAccess.Write, FileShare.None))
                {
                    serializer.Serialize(file, state);
                    file.Flush(true);
                }
                if (File.Exists(path)) File.Replace(stage, path, preserveBackup ? null : path + ".bak", true);
                else File.Move(stage, path);
                preserveBackup = false;
            }
            finally { if (File.Exists(stage)) File.Delete(stage); }
        }
    }
}
