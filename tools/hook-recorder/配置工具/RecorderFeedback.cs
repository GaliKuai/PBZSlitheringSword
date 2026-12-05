using System;
using System.Drawing;
using System.Globalization;
using System.IO;
using System.Media;
using System.Text;
using System.Text.RegularExpressions;
using System.Windows.Forms;

static class RecorderFeedback
{
    static readonly string[] Required = { "events.tsv", "ue4ss.log", "game.log", "summary.tsv" };
    static readonly Regex Id = new Regex(@"\A[0-9]{8}-[0-9]{6}Z-[0-9]{3,}\z", RegexOptions.CultureInvariant);
    static readonly Regex Device = new Regex(@"\A(?:CON|PRN|AUX|NUL|CONIN\$|CONOUT\$|COM[1-9¹²³]|LPT[1-9¹²³])\z", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);

    static string FolderName(string input)
    {
        string name = input.Trim();
        if (name.Length == 0 || name.Length > 80 || name.EndsWith(".", StringComparison.Ordinal) ||
            name.IndexOfAny(Path.GetInvalidFileNameChars()) >= 0 ||
            Device.IsMatch(name.Split('.')[0].TrimEnd()) || name.Equals("pending", StringComparison.OrdinalIgnoreCase))
            throw new ArgumentException("请输入 1–80 个有效字符。名称不能包含 \\/:*?\"<>|、以句点结尾，或使用 Windows 保留名称。");
        return name;
    }

    static string Publish(string root, string id, string name)
    {
        if (!Id.IsMatch(id)) throw new ArgumentException("录制编号无效。");
        name = FolderName(name);
        string staging = Path.Combine(root, "pending", id);
        foreach (string file in Required)
            if (!File.Exists(Path.Combine(staging, file))) throw new IOException("录制尚未导出完整。原文件仍在待命名目录。");
        for (int number = 1; number <= 1000; number++)
        {
            string suffix = number == 1 ? "" : " (" + number.ToString(CultureInfo.InvariantCulture) + ")";
            string destination = Path.Combine(root, name + suffix);
            if (Directory.Exists(destination) || File.Exists(destination)) continue;
            try { Directory.Move(staging, destination); return destination; }
            catch (IOException) { if (!Directory.Exists(destination) && !File.Exists(destination)) throw; }
        }
        throw new IOException("同名录制过多，请换一个名称。");
    }

    static byte[] Wave(bool start)
    {
        const int rate = 22050, length = 2205, pause = 441;
        int first = start ? 520 : 780, second = start ? 780 : 520;
        const int size = (2 * length + pause) * 2;
        using (var stream = new MemoryStream())
        using (var writer = new BinaryWriter(stream))
        {
            writer.Write(Encoding.ASCII.GetBytes("RIFF")); writer.Write(size + 36);
            writer.Write(Encoding.ASCII.GetBytes("WAVEfmt ")); writer.Write(16);
            writer.Write((short)1); writer.Write((short)1); writer.Write(rate);
            writer.Write(rate * 2); writer.Write((short)2); writer.Write((short)16);
            writer.Write(Encoding.ASCII.GetBytes("data")); writer.Write(size);
            for (int part = 0; part < 2; part++)
            {
                if (part == 1) for (int i = 0; i < pause; i++) writer.Write((short)0);
                int frequency = part == 0 ? first : second;
                for (int i = 0; i < length; i++)
                {
                    double envelope = Math.Min(1.0, Math.Min(i, length - 1 - i) / 160.0);
                    writer.Write((short)(6800 * envelope * Math.Sin(2 * Math.PI * frequency * i / rate)));
                }
            }
            return stream.ToArray();
        }
    }

    static void Play(bool start)
    {
        try
        {
            using (var stream = new MemoryStream(Wave(start)))
            using (var sound = new SoundPlayer(stream)) sound.PlaySync();
        }
        catch (InvalidOperationException) { }
        catch (TimeoutException) { }
    }

    static void NameRecording(string root, string id)
    {
        using (var form = new Form())
        {
            form.Text = "保存 Hook 录制";
            form.ClientSize = new Size(420, 161);
            form.Font = new Font("Microsoft YaHei UI", 10);
            form.AutoScaleMode = AutoScaleMode.Font;
            form.FormBorderStyle = FormBorderStyle.FixedDialog;
            form.StartPosition = FormStartPosition.CenterScreen;
            form.MaximizeBox = false;
            form.MinimizeBox = false;
            form.TopMost = true;
            var request = new Label { Left=19, Top=17, Width=379, Height=24, Text="给这段录制起个名字。" };
            var name = new TextBox { Left=20, Top=46, Width=379, MaxLength=80, Text=id, AccessibleName="录制名称" };
            var hint = new Label { Left=19, Top=80, Width=381, Height=42, Text="同名会自动加序号。关闭窗口会按录制时间保存。" };
            var fallback = new Button { Left=184, Top=124, Width=110, Height=28, Text="按时间保存" };
            var confirm = new Button { Left=307, Top=124, Width=92, Height=28, Text="确认保存" };
            form.Controls.AddRange(new Control[] { request, name, hint, fallback, confirm });
            form.AcceptButton = confirm;
            form.CancelButton = fallback;
            bool saved = false;
            Action<string> save = value => {
                Publish(root,id,value);
                saved = true;
                form.Close();
            };
            confirm.Click += delegate {
                try { save(name.Text); }
                catch (ArgumentException error) { hint.Text=error.Message; name.Focus(); }
                catch (IOException error) { hint.Text=error.Message; }
                catch (UnauthorizedAccessException error) { hint.Text=error.Message; }
            };
            fallback.Click += delegate { form.Close(); };
            form.FormClosing += delegate {
                if (saved) return;
                try { Publish(root,id,id); }
                catch (Exception error) {
                    MessageBox.Show(form, "录制保留在 pending 目录。\n" + error.Message, form.Text, MessageBoxButtons.OK, MessageBoxIcon.Warning);
                }
            };
            form.Shown += delegate { form.Activate(); name.Focus(); name.SelectAll(); };
            form.ShowDialog();
        }
    }

    [STAThread]
    static int Main(string[] args)
    {
        if (args.Length == 1 && args[0] == "--start") { Play(true); return 0; }
        if (args.Length == 1 && args[0] == "--stop") { Play(false); return 0; }
        if (args.Length == 2 && args[0] == "--self-test") return Test(args[1]);
        bool fixture = args.Length == 3 && args[0] == "--fixture";
        string id = fixture ? args[2] : args.Length == 2 && args[0] == "--finish" ? args[1] : "";
        if (!Id.IsMatch(id)) return 2;
        string root = fixture ? Path.GetFullPath(args[1]) : Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "PBZHookRecorder");
        Play(false);
        Application.EnableVisualStyles();
        Application.SetCompatibleTextRenderingDefault(false);
        NameRecording(root,id);
        return 0;
    }

    static int Test(string root)
    {
        Directory.CreateDirectory(root);
        try
        {
            const string id = "20990101-000000Z-001";
            foreach (string bad in new[] { "..", "../outside", "NUL.txt", "COM¹", "bad?", "pending", "a." })
            {
                bool rejected = false;
                try { FolderName(bad); } catch (ArgumentException) { rejected = true; }
                if (!rejected) throw new Exception("Name accepted: " + bad);
            }
            string staging = Path.Combine(root,"pending",id);
            for (int round = 1; round <= 2; round++)
            {
                Directory.CreateDirectory(staging);
                foreach (string file in Required) File.WriteAllText(Path.Combine(staging,file),"fixture");
                string destination = Publish(root,id,"  跨地图读档  ");
                string expected = round == 1 ? "跨地图读档" : "跨地图读档 (2)";
                if (Path.GetFileName(destination) != expected || Directory.Exists(staging) || !File.Exists(Path.Combine(destination,"summary.tsv")))
                    throw new Exception("Publish or collision failed.");
            }
            byte[] begin = Wave(true), end = Wave(false);
            if (begin.Length != end.Length || Convert.ToBase64String(begin) == Convert.ToBase64String(end)) throw new Exception("Cue mismatch.");
            File.WriteAllText(Path.Combine(root,"passed.txt"),"invalid paths, Unicode folder, no overwrite, distinct WAV cues");
            return 0;
        }
        catch (Exception error) { File.WriteAllText(Path.Combine(root,"failed.txt"),error.ToString()); return 1; }
    }
}

