using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Text;
using System.Windows.Forms;

static class KeysIni
{
    internal static readonly Encoding Utf8 = new UTF8Encoding(false, true);
    static readonly string[] Digits = { "ZERO", "ONE", "TWO", "THREE", "FOUR", "FIVE", "SIX", "SEVEN", "EIGHT", "NINE" };
    static readonly Dictionary<Keys, string> Names = new Dictionary<Keys, string> {
        { Keys.Back, "BACKSPACE" }, { Keys.Tab, "TAB" }, { Keys.Return, "RETURN" },
        { Keys.Pause, "PAUSE" }, { Keys.CapsLock, "CAPS_LOCK" }, { Keys.Escape, "ESCAPE" },
        { Keys.Space, "SPACE" }, { Keys.PageUp, "PAGE_UP" }, { Keys.PageDown, "PAGE_DOWN" },
        { Keys.End, "END" }, { Keys.Home, "HOME" }, { Keys.Left, "LEFT_ARROW" },
        { Keys.Up, "UP_ARROW" }, { Keys.Right, "RIGHT_ARROW" }, { Keys.Down, "DOWN_ARROW" },
        { Keys.PrintScreen, "PRINT_SCREEN" }, { Keys.Insert, "INS" }, { Keys.Delete, "DEL" },
        { Keys.Multiply, "MULTIPLY" }, { Keys.Add, "ADD" }, { Keys.Subtract, "SUBTRACT" },
        { Keys.Decimal, "DECIMAL" }, { Keys.Divide, "DIVIDE" }, { Keys.NumLock, "NUM_LOCK" },
        { Keys.Scroll, "SCROLL_LOCK" }, { Keys.OemSemicolon, "OEM_ONE" }, { Keys.Oemplus, "OEM_PLUS" },
        { Keys.Oemcomma, "OEM_COMMA" }, { Keys.OemMinus, "OEM_MINUS" }, { Keys.OemPeriod, "OEM_PERIOD" },
        { Keys.OemQuestion, "OEM_TWO" }, { Keys.Oemtilde, "OEM_THREE" }, { Keys.OemOpenBrackets, "OEM_FOUR" },
        { Keys.OemPipe, "OEM_FIVE" }, { Keys.OemCloseBrackets, "OEM_SIX" }, { Keys.OemQuotes, "OEM_SEVEN" }
    };
    internal static bool IsModifier(Keys key)
    {
        return key == Keys.ControlKey || key == Keys.LControlKey || key == Keys.RControlKey ||
            key == Keys.ShiftKey || key == Keys.LShiftKey || key == Keys.RShiftKey ||
            key == Keys.Menu || key == Keys.LMenu || key == Keys.RMenu;
    }
    internal static string FromKey(Keys key, Keys modifiers)
    {
        string primary;
        if (key >= Keys.A && key <= Keys.Z || key >= Keys.F1 && key <= Keys.F24) primary = key.ToString();
        else if (key >= Keys.D0 && key <= Keys.D9) primary = ((int)(key - Keys.D0)).ToString();
        else if (key >= Keys.NumPad0 && key <= Keys.NumPad9) primary = "NUM_" + Digits[(int)(key - Keys.NumPad0)];
        else if (!Names.TryGetValue(key, out primary)) return null;
        return ((modifiers & Keys.Control) != 0 ? "Ctrl+" : "") +
            ((modifiers & Keys.Alt) != 0 ? "Alt+" : "") +
            ((modifiers & Keys.Shift) != 0 ? "Shift+" : "") + primary;
    }
    static string Normalize(string value)
    {
        string primary = null;
        var mods = new HashSet<string>();
        foreach (string part in value.Split('+'))
        {
            string token = part.Trim().ToUpperInvariant();
            if (token == "CONTROL") token = "CTRL";
            if (token == "CTRL" || token == "ALT" || token == "SHIFT")
            {
                if (!mods.Add(token)) throw new FormatException("热键有重复的修饰键。");
                continue;
            }
            if (primary != null || token.Length == 0 || !token.All(c => c >= 'A' && c <= 'Z' || c >= '0' && c <= '9' || c == '_'))
                throw new FormatException("热键需要一个主键。");
            primary = token;
        }
        if (primary == null) throw new FormatException("热键缺少主键。");
        return (mods.Contains("CTRL") ? "Ctrl+" : "") + (mods.Contains("ALT") ? "Alt+" : "") +
            (mods.Contains("SHIFT") ? "Shift+" : "") + primary;
    }
    internal static string[] Read(byte[] data)
    {
        if (data == null || data.Length > 4096) throw new FormatException("热键文件为空或超过 4 KiB。");
        var fields = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        foreach (string line in Utf8.GetString(data).TrimStart('\uFEFF').Split('\n'))
        {
            string body = line.Split(';', '#')[0].Trim();
            if (body.Length == 0) continue;
            string[] pair = body.Split(new[] { '=' }, 2);
            string name = pair[0].Trim();
            if (pair.Length != 2 || !name.Equals("Start", StringComparison.OrdinalIgnoreCase) && !name.Equals("Stop", StringComparison.OrdinalIgnoreCase) || fields.ContainsKey(name))
                throw new FormatException("热键文件需要各一行 Start 和 Stop。");
            fields.Add(name, Normalize(pair[1]));
        }
        if (!fields.ContainsKey("Start") || !fields.ContainsKey("Stop")) throw new FormatException("热键文件缺少 Start 或 Stop。");
        return new[] { fields["Start"], fields["Stop"] };
    }
    internal static byte[] Snapshot(string path) { return File.Exists(path) ? File.ReadAllBytes(path) : null; }
    internal static byte[] Save(string path, byte[] baseline, string[] values)
    {
        string temp = path + "." + Guid.NewGuid().ToString("N") + ".tmp";
        byte[] data = Utf8.GetBytes("Start=" + values[0] + "\nStop=" + values[1] + "\n");
        try
        {
            File.WriteAllBytes(temp, data);
            byte[] current = Snapshot(path);
            if (current == null ? baseline != null : baseline == null || !current.SequenceEqual(baseline))
                throw new IOException("热键已被其他窗口修改。请关闭后重新打开配置工具。");
            if (current == null) File.Move(temp, path);
            else File.Replace(temp, path, path + ".bak", true);
            return data;
        }
        finally { if (File.Exists(temp)) File.Delete(temp); }
    }
}

sealed class RecorderForm : Form, IMessageFilter
{
    static readonly Color Ink = Color.FromArgb(29, 44, 36);
    static readonly Color Accent = Color.FromArgb(40, 100, 72);
    readonly string configPath, directory;
    readonly string[] values;
    readonly Label status = new Label();
    readonly Label[] readings = new Label[2];
    readonly Button[] change = new Button[2];
    byte[] baseline;
    int armed = -1;
    Keys release = Keys.None;

    internal RecorderForm(string directory, string fallback)
    {
        this.directory = directory;
        Directory.CreateDirectory(directory);
        configPath = Path.Combine(directory, "hotkeys.ini");
        baseline = KeysIni.Snapshot(configPath);
        string initial = "保存后重启游戏生效。";
        try { values = KeysIni.Read(baseline ?? File.ReadAllBytes(fallback)); }
        catch (FormatException) { values = KeysIni.Read(File.ReadAllBytes(fallback)); initial = "现有热键文件读不出，请重新设置后保存。"; }

        Text = "切刀 Hook 录制器";
        Font = new Font("Microsoft YaHei UI", 10f);
        AutoScaleMode = AutoScaleMode.Font;
        BackColor = Color.FromArgb(245, 248, 244);
        ForeColor = Ink;
        FormBorderStyle = FormBorderStyle.FixedDialog;
        StartPosition = FormStartPosition.CenterScreen;
        MaximizeBox = false;
        ClientSize = new Size(510, 288);
        var heading = new Label { Text = "录制热键", Font = new Font(Font, FontStyle.Bold), AutoSize = true, Location = new Point(24, 20) };
        Controls.Add(heading);
        Controls.Add(new Label { Text = "点“修改”后按下单键或组合键。两项相同时，按一次开始，再按一次停止。",
            Location = new Point(24, 49), Size = new Size(462, 44), ForeColor = Color.FromArgb(70, 91, 77) });
        for (int i = 0; i < 2; i++)
        {
            int index = i, y = 96 + 47 * i;
            Controls.Add(new Label { Text = i == 0 ? "开始采集" : "停止采集", Location = new Point(24, y + 7), AutoSize = true });
            readings[i] = new Label { AccessibleName = i == 0 ? "当前开始键" : "当前停止键", Text = values[i],
                Location = new Point(119, y), Size = new Size(255, 33), TextAlign = ContentAlignment.MiddleLeft,
                BackColor = Color.White, Padding = new Padding(10, 0, 0, 0) };
            change[i] = BuildButton("修改", 385, y, 100, false);
            change[i].AccessibleName = i == 0 ? "修改开始键" : "修改停止键";
            change[i].Click += delegate { Arm(armed == index ? -1 : index); };
            Controls.Add(readings[i]);
        }
        status.Text = initial;
        status.Location = new Point(24, 192);
        status.Size = new Size(461, 45);
        Controls.Add(status);
        BuildButton("打开录制目录", 24, 243, 141, false).Click += delegate {
            try { Process.Start("explorer.exe", "\"" + directory + "\""); }
            catch (Exception error) { status.Text = error.Message; }
        };
        BuildButton("保存热键", 385, 243, 100, true).Click += delegate {
            Arm(-1);
            try { baseline = KeysIni.Save(configPath, baseline, values); status.Text = "已保存，重启游戏后生效。"; }
            catch (Exception error) { status.Text = error.Message; }
        };
        Deactivate += delegate { if (armed >= 0) Arm(-1); release = Keys.None; };
        Application.AddMessageFilter(this);
    }

    Button BuildButton(string text, int x, int y, int width, bool primary)
    {
        var button = new Button { Text = text, FlatStyle = FlatStyle.Flat, Location = new Point(x, y),
            Size = new Size(width, 34), BackColor = primary ? Accent : Color.White, ForeColor = primary ? Color.White : Ink };
        button.FlatAppearance.BorderColor = primary ? Accent : Color.FromArgb(207, 219, 208);
        Controls.Add(button);
        return button;
    }
    void Arm(int index)
    {
        armed = index;
        for (int i = 0; i < 2; i++)
        {
            readings[i].Text = i == index ? "等待按键…" : values[i];
            change[i].Text = i == index ? "取消" : "修改";
        }
        if (index >= 0) status.Text = "请按下想用的键，修饰键请和主键一起按。";
        else status.Text = "保存后重启游戏生效。";
    }
    public bool PreFilterMessage(ref Message message)
    {
        bool down = message.Msg == 0x0100 || message.Msg == 0x0104;
        bool up = message.Msg == 0x0101 || message.Msg == 0x0105;
        if ((!down && !up) || Form.ActiveForm != this) return false;
        long raw = message.WParam.ToInt64();
        if (raw < 0 || raw > 255) return false;
        var key = (Keys)raw;
        if (up && release != Keys.None && key == release)
        {
            release = Keys.None;
            return true;
        }
        if (armed < 0 || !down) return false;
        if (KeysIni.IsModifier(key)) return true;
        string chord = KeysIni.FromKey(key, ModifierKeys);
        if (chord == null) { status.Text = "这个键暂不支持，请另按一个键。"; return true; }
        values[armed] = chord;
        release = key;
        Arm(-1);
        status.Text = "已选 " + chord + "。点击“保存热键”应用。";
        return true;
    }
    protected override void Dispose(bool disposing)
    {
        if (disposing) Application.RemoveMessageFilter(this);
        base.Dispose(disposing);
    }
}

static class Program
{
    [STAThread]
    static int Main(string[] args)
    {
        string fallback = Path.GetFullPath(Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "..", "hotkeys.ini"));
        if (args.Length == 2 && args[0] == "--self-test") return Test(args[1], fallback);
        Application.EnableVisualStyles();
        Application.SetCompatibleTextRenderingDefault(false);
        string folder = args.Length == 2 && args[0] == "--fixture" ? Path.GetFullPath(args[1]) :
            Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "PBZHookRecorder");
        try { Application.Run(new RecorderForm(folder, fallback)); return 0; }
        catch (Exception error) { MessageBox.Show(error.Message, "切刀 Hook 录制器", MessageBoxButtons.OK, MessageBoxIcon.Error); return 1; }
    }
    static int Test(string folder, string fallback)
    {
        Directory.CreateDirectory(folder);
        string path = Path.Combine(folder, "hotkeys.ini");
        try
        {
            var defaults = KeysIni.Read(File.ReadAllBytes(fallback));
            if (!defaults.All(value => value == "Ctrl+Alt+F11")) throw new Exception("Wrong defaults");
            if (KeysIni.FromKey(Keys.J, Keys.None) != "J" || KeysIni.FromKey(Keys.F12, Keys.Control | Keys.Alt) != "Ctrl+Alt+F12") throw new Exception("Key mapping");
            byte[] first = KeysIni.Save(path, null, new[] { "J", "Ctrl+Alt+F12" });
            byte[] second = KeysIni.Save(path, first, new[] { "Shift+F8", "F9" });
            if (!KeysIni.Read(second).SequenceEqual(new[] { "Shift+F8", "F9" }) || !File.ReadAllBytes(path + ".bak").SequenceEqual(first)) throw new Exception("Write/read/backup");
            bool conflict = false;
            try { KeysIni.Save(path, first, defaults); } catch (IOException) { conflict = true; }
            if (!conflict || !File.ReadAllBytes(path).SequenceEqual(second)) throw new Exception("Lost update");
            File.WriteAllText(Path.Combine(folder, "passed.txt"), "defaults, single key, chord, save, readback, backup, conflict");
            return 0;
        }
        catch (Exception error) { File.WriteAllText(Path.Combine(folder, "failed.txt"), error.ToString()); return 1; }
    }
}
