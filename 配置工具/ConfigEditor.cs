using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Web.Script.Serialization;
using System.Windows.Forms;

internal static class ConfigData {
    internal static readonly JavaScriptSerializer Json = new JavaScriptSerializer { MaxJsonLength = 16777216, RecursionLimit = 32 };
    internal static string BaseDir = AppDomain.CurrentDomain.BaseDirectory;
    internal static Dictionary<string, object> Object(string text) {
        StrictJson.Check(text);
        var data = Json.DeserializeObject(text) as Dictionary<string, object>;
        if (data == null) throw new Exception("配置必须是 JSON 对象。");
        // Runtime rejects duplicate keys. Check keys at every object depth, ignoring quoted content.
        var keys = new Stack<HashSet<string>>(); int i = 0;
        while (i < text.Length) {
            char c = text[i++];
            if (c == '{') keys.Push(new HashSet<string>());
            else if (c == '}') keys.Pop();
            else if (c == '"') {
                int start = i - 1;
                while (i < text.Length) { char q = text[i++]; if (q == '\\') i++; else if (q == '"') break; }
                int end = i; while (i < text.Length && Char.IsWhiteSpace(text[i])) i++;
                if (i < text.Length && text[i] == ':' && keys.Count > 0) {
                    string key = Json.Deserialize<string>(text.Substring(start, end - start));
                    if (!keys.Peek().Add(key)) throw new Exception("配置含重复字段：" + key);
                }
            }
        }
        return data;
    }
    internal static Dictionary<string, object> Read(string path) {
        if (new FileInfo(path).Length > 65536) throw new Exception("配置文件超过 64 KiB。");
        return Object(File.ReadAllText(path, Encoding.UTF8));
    }
    internal static string Hash(byte[] bytes) {
        using (var s = SHA256.Create()) return BitConverter.ToString(s.ComputeHash(bytes)).Replace("-", "");
    }
    static bool IsNumber(object value) {
        return value is int || value is long || value is decimal || value is double || value is float;
    }
    internal static decimal Number(object v) {
        if (!IsNumber(v)) throw new Exception("必须填写数字。");
        return Convert.ToDecimal(v, CultureInfo.InvariantCulture);
    }
    internal static object FormValue(Dictionary<string, object> data, Field field) {
        object value;
        if(data==null)return null;
        if(data.TryGetValue(field.Key,out value))return value;
        return null;
    }
    internal static void Validate(Dictionary<string, object> data, Field[] schema) {
        foreach (var f in schema) {
            object value;
            if (!data.TryGetValue(f.Key, out value)) continue;
            if (f.Boolean) { if (!(value is bool)) throw new Exception(f.Label + "必须是开关。"); }
            else if (f.Choices != null) { if (!(value is string) || !f.Choices.Contains((string)value)) throw new Exception(f.Label + "必须选择列表中的选项。"); }
            else { decimal n = Number(value); if (n < f.Min || n > f.Max) throw new Exception(f.Label + "超出允许范围。"); }
        }
    }
    internal static byte[] Encode(Dictionary<string, object> data) {
        return new UTF8Encoding(false).GetBytes(Json.Serialize(data) + Environment.NewLine);
    }
    internal static Field[] Schema() {
        return Json.Deserialize<Field[]>(File.ReadAllText(Path.Combine(BaseDir, "schema.json"), Encoding.UTF8));
    }
}
public class Field {
    public string Key {get;set;} public string Label {get;set;} public string Group {get;set;}
    public string Hint {get;set;} public decimal Min {get;set;} public decimal Max {get;set;}
    public decimal Default {get;set;} public bool Boolean {get;set;} public bool DefaultBool {get;set;}
    public bool InvertBool {get;set;} public string DefaultChoice {get;set;}
    public string[] Choices {get;set;} public string[] ChoiceLabels {get;set;}
    internal bool DisplayBool(bool value) { return InvertBool ? !value : value; }
}
internal sealed class ConfigStore {
    internal string ModRoot, PathName, CatalogPath, ModId;
    internal Dictionary<string, object> Data;
    readonly Dictionary<string, byte[]> snapshots = new Dictionary<string, byte[]>(StringComparer.OrdinalIgnoreCase);
    internal Action<string,string> TransactionObserver; // Optional deterministic failure/interleaving seam for self-tests.
    sealed class WriteLocks : IDisposable {
        readonly List<Mutex> held=new List<Mutex>();
        internal WriteLocks(IEnumerable<string> paths) {
            try {
                foreach(string path in paths.Select(Path.GetFullPath).Distinct(StringComparer.OrdinalIgnoreCase).OrderBy(p=>p,StringComparer.OrdinalIgnoreCase)) {
                    string key=ConfigData.Hash(Encoding.UTF8.GetBytes(path.ToUpperInvariant()));
                    var mutex=new Mutex(false,"Local\\PBZSlitheringConfig_"+key);
                    bool acquired=false;
                    try { try { acquired=mutex.WaitOne(0); } catch(AbandonedMutexException) { acquired=true; } }
                    catch {mutex.Dispose();throw;}
                    if(!acquired){mutex.Dispose();throw new IOException("另一个配置窗口正在保存，请稍后重新读取。");}
                    held.Add(mutex);
                }
            } catch {Dispose();throw;}
        }
        public void Dispose(){for(int i=held.Count-1;i>=0;i--){held[i].ReleaseMutex();held[i].Dispose();}held.Clear();}
    }
    static bool SameBytes(string path,byte[] expected) {
        byte[] current=File.Exists(path)?File.ReadAllBytes(path):null;
        return current==null?expected==null:expected!=null&&current.SequenceEqual(expected);
    }
    void VerifySnapshots() {
        foreach(var pair in snapshots)if(!SameBytes(pair.Key,pair.Value))
            throw new IOException("配置或管理器记录已被其他程序修改。请重新读取后保存。");
    }
    internal bool Managed { get { return CatalogPath != null; } }
    internal ConfigStore(string root) {
        ModRoot = Path.GetFullPath(root); PathName = Path.Combine(ModRoot, "config.json");
        string local = Path.Combine(ModRoot, "配置工具", "manager.local.json");
        if (File.Exists(local)) {
            var map = ConfigData.Read(local);
            CatalogPath = Path.GetFullPath((string)map["catalog"]); ModId = (string)map["modId"];
            if (!Regex.IsMatch(ModId, "^[a-f0-9]{12}$")) throw new Exception("管理器关联标识无效。");
        }
    }
    Dictionary<string, object> catalog, item;
    string libraryConfig;
    Dictionary<string, object> FileEntry() {
        return ((object[])item["files"]).Cast<Dictionary<string,object>>()
            .Single(f => (string)f["fileName"] == "PBZSlitheringSword/config.json" && (string)f["target"] == "Ue4ssMods");
    }
    internal void Load(Field[] schema) {
        snapshots.Clear(); catalog = null; item = null; libraryConfig = null;
        if (Managed) {
            snapshots[CatalogPath] = File.ReadAllBytes(CatalogPath);
            catalog = ConfigData.Object(Encoding.UTF8.GetString(snapshots[CatalogPath]).TrimStart('\ufeff'));
            item = ((object[])catalog["mods"]).Cast<Dictionary<string,object>>().Single(m => (string)m["id"] == ModId);
            var entry = FileEntry();
            libraryConfig = Path.Combine(Path.GetDirectoryName(CatalogPath), "library", ModId, "Ue4ssMods", "PBZSlitheringSword", "config.json");
            string deployed = entry["deployedPath"] as string;
            if ((bool)item["enabled"]) {
                if (String.IsNullOrEmpty(deployed) || !String.Equals(Path.GetFileName(Path.GetDirectoryName(deployed)), "PBZSlitheringSword", StringComparison.OrdinalIgnoreCase))
                    throw new Exception("管理器中的配置路径无效。");
                PathName = Path.GetFullPath(deployed);
                snapshots[PathName] = File.ReadAllBytes(PathName);
            } else PathName = libraryConfig;
            snapshots[libraryConfig] = File.ReadAllBytes(libraryConfig);
        } else snapshots[PathName] = File.Exists(PathName) ? File.ReadAllBytes(PathName) : null;
        var bytes = snapshots[PathName];
        Data = bytes == null ? new Dictionary<string,object>() : ConfigData.Object(Encoding.UTF8.GetString(bytes).TrimStart('\ufeff'));
        if (bytes != null && bytes.Length > 65536) throw new Exception("配置文件超过 64 KiB。");
        ConfigData.Validate(Data, schema);
    }
    internal static void CheckProcesses() {
        if (Process.GetProcessesByName("PBZ").Length > 0) throw new Exception("请先退出游戏，再保存配置。");
        if (Process.GetProcessesByName("UEModManager").Length > 0) throw new Exception("请先退出 MOD 管理器，再保存配置。");
    }
    internal string Save(Dictionary<string,object> values, Field[] schema, bool checkProcesses) {
        using(var mutexes=new WriteLocks(snapshots.Keys))return SaveLocked(values,schema,checkProcesses);
    }
    string SaveLocked(Dictionary<string,object> values, Field[] schema, bool checkProcesses) {
        if (checkProcesses) CheckProcesses();
        ConfigData.Validate(values, schema);
        VerifySnapshots();
        byte[] bytes = ConfigData.Encode(values);
        if (bytes.Length > 65536) throw new Exception("保存内容超过 64 KiB。");
        var writes = new Dictionary<string,byte[]>(StringComparer.OrdinalIgnoreCase);
        writes[PathName] = bytes;
        if (Managed) {
            writes[libraryConfig] = bytes;
            var entry = FileEntry(); entry["size"] = bytes.Length; entry["sha256"] = ConfigData.Hash(bytes);
            writes[CatalogPath] = ConfigData.Encode(catalog);
        }
        // Stage every write before replacement; backups remain available if a later replacement fails.
        string stamp = DateTime.UtcNow.ToString("yyyyMMdd-HHmmss-fff") + "-" + Guid.NewGuid().ToString("N").Substring(0,8);
        var backups = new Dictionary<string,string>(); var staged = new Dictionary<string,string>(); var replaced = new List<string>();
        try {
            foreach (var pair in writes) {
                string parent = Path.GetDirectoryName(pair.Key);
                string backupDir = Path.Combine(parent, "config-backups"); Directory.CreateDirectory(backupDir);
                if (snapshots[pair.Key]!=null)backups[pair.Key]=Path.Combine(backupDir, Path.GetFileName(pair.Key) + "." + stamp + ".bak");
                string temp = pair.Key + "." + stamp + ".tmp";
                using (var stream = new FileStream(temp, FileMode.CreateNew, FileAccess.Write, FileShare.None)) { stream.Write(pair.Value,0,pair.Value.Length); stream.Flush(true); }
                staged[pair.Key] = temp;
            }
            if(TransactionObserver!=null)TransactionObserver("staged",null);
            VerifySnapshots();
            foreach (var pair in writes) {
                if(TransactionObserver!=null)TransactionObserver("beforeCommit",pair.Key);
                if(!SameBytes(pair.Key,snapshots[pair.Key]))throw new IOException("提交前检测到外部修改，已中止。");
                // Replace atomically captures the actually displaced bytes. A
                // writer racing the last check must not disappear unnoticed.
                if(backups.ContainsKey(pair.Key))File.Replace(staged[pair.Key],pair.Key,backups[pair.Key]);
                else File.Move(staged[pair.Key],pair.Key);
                replaced.Add(pair.Key);
                if(TransactionObserver!=null)TransactionObserver("committed",pair.Key);
                if(backups.ContainsKey(pair.Key)&&!File.ReadAllBytes(backups[pair.Key]).SequenceEqual(snapshots[pair.Key]))
                    throw new IOException("原子替换捕获到并发写入，将保留该版本并回滚。");
                if(!SameBytes(pair.Key,pair.Value))throw new IOException("提交读回冲突，外部修改已保留。");
            }
        } catch (Exception original) {
            var errors = new List<string>();
            foreach (string path in replaced.AsEnumerable().Reverse()) {
                try {
                    if(!SameBytes(path,writes[path]))throw new IOException("回滚目标已被第三方修改，保留当前文件："+path);
                    if(backups.ContainsKey(path)) {
                        string recovery=path+"."+stamp+".recover";
                        string displaced=Path.Combine(Path.GetDirectoryName(backups[path]),Path.GetFileName(path)+"."+stamp+".rollback-displaced");
                        File.Copy(backups[path],recovery);
                        File.Replace(recovery,path,displaced);
                        // Preserve all displaced bytes even if a non-cooperating
                        // editor races this final ownership check.
                        if(!File.ReadAllBytes(displaced).SequenceEqual(writes[path]))
                            throw new IOException("回滚期间发现并发版本，已保存在："+displaced);
                    } else {
                        string displaced=path+"."+stamp+".rollback-displaced";
                        File.Move(path,displaced);
                        if(!File.ReadAllBytes(displaced).SequenceEqual(writes[path])) {
                            if(!File.Exists(path))File.Move(displaced,path);
                            throw new IOException("回滚新文件时发现并发版本，已保留。");
                        }
                        File.Delete(displaced);
                    }
                }
                catch (Exception e) { errors.Add(e.Message); }
            }
            throw new Exception("保存失败：" + original.Message + (errors.Count == 0 ? "；已恢复本次替换。" : "；部分恢复失败，请使用 config-backups 中的备份：" + String.Join("；",errors)));
        } finally { foreach (var p in staged.Values) if (File.Exists(p)) { try { File.Delete(p); } catch {} } }
        Load(schema);
        return Path.Combine(Path.GetDirectoryName(PathName), "config-backups");
    }
}
internal sealed class PresetStore {
    internal const int Count = 3;
    internal const int NameLimit = 40;
    internal sealed class Preset {
        internal string Name;
        internal Dictionary<string,object> Values;
    }
    readonly string directory;
    readonly string bundledDirectory;
    internal PresetStore(string path,string bundledPath=null) {
        directory=path;
        bundledDirectory=bundledPath;
    }
    internal static PresetStore ForCurrentUser(string bundledPath) {
        return new PresetStore(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            "PBZSlitheringSword", "presets"),bundledPath);
    }
    static string SlotFile(int index) {
        if(index<0 || index>=Count)throw new ArgumentOutOfRangeException("index");
        return (index+1).ToString(CultureInfo.InvariantCulture)+".json";
    }
    string SlotPath(int index) { return Path.Combine(directory,SlotFile(index)); }
    static string ValidateName(string name) {
        if(name==null || name.Trim().Length==0 || name.Length>NameLimit || name.Any(Char.IsControl))
            throw new Exception("预设名称须为 1～40 个字符。");
        return name.Trim();
    }
    internal Preset Load(int index,Field[] schema) {
        string path=SlotPath(index);
        if(!File.Exists(path) && bundledDirectory!=null)path=Path.Combine(bundledDirectory,SlotFile(index));
        if(!File.Exists(path))return null;
        var data=ConfigData.Read(path);
        object name,raw;
        if(!data.TryGetValue("name",out name) || !data.TryGetValue("values",out raw) || !(raw is Dictionary<string,object>))
            throw new Exception("预设内容无法读取。");
        var values=(Dictionary<string,object>)raw;
        ConfigData.Validate(values,schema);
        return new Preset {Name=ValidateName(name as string),Values=values};
    }
    internal void Save(int index,string name,Dictionary<string,object> values,Field[] schema) {
        string path=SlotPath(index);
        name=ValidateName(name);
        ConfigData.Validate(values,schema);
        var snapshot=schema.Where(f=>values.ContainsKey(f.Key)).ToDictionary(f=>f.Key,f=>values[f.Key]);
        var data=new Dictionary<string,object> {{"name",name},{"values",snapshot}};
        Directory.CreateDirectory(directory);
        string temp=path+"."+Guid.NewGuid().ToString("N")+".tmp";
        try {
            File.WriteAllBytes(temp,ConfigData.Encode(data));
            if(File.Exists(path))File.Replace(temp,path,null);else File.Move(temp,path);
        } finally {
            if(File.Exists(temp))File.Delete(temp);
        }
    }
    internal bool Exists(int index) { return File.Exists(SlotPath(index)); }
}
internal sealed class Editor : Form {
    readonly Field[] schema; readonly ConfigStore store;
    readonly Dictionary<string,Control> inputs = new Dictionary<string,Control>();
    readonly Label status = new Label(); readonly Label location = new Label();
    readonly PresetStore presets;
    readonly ComboBox presetSlots=new ComboBox {DropDownStyle=ComboBoxStyle.DropDownList,Width=330};
    readonly TextBox presetName=new TextBox {Width=330,MaxLength=PresetStore.NameLimit};
    readonly Label presetStatus=new Label {AutoSize=true,MaximumSize=new Size(665,0)};
    bool dirty, loading, loaded;
    internal Editor(string root,PresetStore presets) {
        this.presets=presets;
        schema = ConfigData.Schema(); store = new ConfigStore(root);
        Text = "灵蛇软剑 · 配置工具"; Font = new Font("Microsoft YaHei UI",10); StartPosition = FormStartPosition.CenterScreen;
        ClientSize = new Size(890,680); MinimumSize = new Size(820,640); AutoScaleMode = AutoScaleMode.Dpi;
        var layout = new TableLayoutPanel { Dock=DockStyle.Fill, Padding=new Padding(20), ColumnCount=1, RowCount=5 };
        layout.RowStyles.Add(new RowStyle(SizeType.Absolute,45)); layout.RowStyles.Add(new RowStyle(SizeType.Absolute,44));
        layout.RowStyles.Add(new RowStyle(SizeType.Percent,100)); layout.RowStyles.Add(new RowStyle(SizeType.Absolute,57)); layout.RowStyles.Add(new RowStyle(SizeType.Absolute,48));
        layout.Controls.Add(new Label { Text="灵蛇软剑配置", Font=new Font(Font.FontFamily,19,FontStyle.Bold), AutoSize=true },0,0);
        location.Dock=DockStyle.Fill; location.AutoEllipsis=true; layout.Controls.Add(location,0,1);
        var tabs = new TabControl { Dock=DockStyle.Fill, Padding=new Point(18,8) }; layout.Controls.Add(tabs,0,2);
        foreach (string group in schema.Select(f=>f.Group).Distinct()) {
            var page = new TabPage(group) { Padding=new Padding(12), AutoScroll=true };
            var rows = new TableLayoutPanel { Dock=DockStyle.Top, AutoSize=true, ColumnCount=3 };
            rows.ColumnStyles.Add(new ColumnStyle(SizeType.Absolute,200)); rows.ColumnStyles.Add(new ColumnStyle(SizeType.Absolute,155)); rows.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,100));
            int row=0;
            foreach (var f in schema.Where(f=>f.Group==group)) {
                rows.RowStyles.Add(new RowStyle(SizeType.Absolute,61));
                rows.Controls.Add(new Label {Text=f.Label,AutoSize=true,Anchor=AnchorStyles.Left},0,row);
                Control input;
                if (f.Boolean) { var check=new CheckBox {Text="开启",AutoSize=true,Anchor=AnchorStyles.Left}; check.CheckedChanged+=(s,e)=>Changed(); input=check; }
                else if (f.Choices != null) { var choice=new ComboBox {DropDownStyle=ComboBoxStyle.DropDownList,Width=135,Anchor=AnchorStyles.Left}; choice.Items.AddRange(f.ChoiceLabels); choice.SelectedIndexChanged+=(s,e)=>Changed(); input=choice; }
                else { var number=new NumericUpDown {Minimum=f.Min,Maximum=f.Max,DecimalPlaces=4,Increment=f.Max<=10?0.05m:1m,ThousandsSeparator=false,Width=135,Anchor=AnchorStyles.Left}; number.ValueChanged+=(s,e)=>Changed(); input=number; }
                inputs[f.Key]=input; rows.Controls.Add(input,1,row);
                rows.Controls.Add(new Label {Text=f.Hint,AutoSize=true,MaximumSize=new Size(410,0),Anchor=AnchorStyles.Left},2,row++);
            }
            page.Controls.Add(rows); tabs.TabPages.Add(page);
        }
        tabs.TabPages.Add(PresetPage());
        status.Dock=DockStyle.Fill; status.Padding=new Padding(0,10,0,0); layout.Controls.Add(status,0,3);
        var buttons=new FlowLayoutPanel {Dock=DockStyle.Fill,FlowDirection=FlowDirection.RightToLeft};
        Action<string,Action> button=(text,action)=>{var b=new Button {Text=text,AutoSize=true,Height=34,Padding=new Padding(10,2,10,2)};b.Click+=(s,e)=>{try{action();}catch(Exception ex){MessageBox.Show(this,ex.Message,"无法完成",MessageBoxButtons.OK,MessageBoxIcon.Warning);}};buttons.Controls.Add(b);};
        button("保存配置",Save); button("恢复默认值",Defaults); button("重新读取",Reload);
        button("打开配置目录",()=>Process.Start("explorer.exe",Path.GetDirectoryName(store.PathName)));
        layout.Controls.Add(buttons,0,4); Controls.Add(layout);
        FormClosing+=(s,e)=>{if(dirty && MessageBox.Show(this,"尚有未保存的修改，确定关闭？","关闭配置工具",MessageBoxButtons.YesNo,MessageBoxIcon.Question)!=DialogResult.Yes)e.Cancel=true;};
        Shown+=(s,e)=>{RefreshPresetSlots(0);try{Reload();}catch(Exception ex){status.Text="读取失败："+ex.Message;MessageBox.Show(this,ex.Message+"\n原文件未修改；请修正后重新读取。","配置读取失败");}};
    }
    TabPage PresetPage() {
        var page=new TabPage("自定义预设") {Padding=new Padding(20),AutoScroll=true};
        var rows=new TableLayoutPanel {Dock=DockStyle.Top,AutoSize=true,ColumnCount=2,RowCount=5};
        rows.ColumnStyles.Add(new ColumnStyle(SizeType.Absolute,125));
        rows.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,100));
        var instructions=new Label {Text="每套预设保存整个表单。包内预设可直接载入，另存后使用本地版本。点击底部“保存配置”并重启游戏后生效。",
            AutoSize=true,MaximumSize=new Size(695,0),Margin=new Padding(0,0,0,24)};
        rows.Controls.Add(instructions,0,0);rows.SetColumnSpan(instructions,2);
        rows.Controls.Add(new Label {Text="预设位置",AutoSize=true,Anchor=AnchorStyles.Left},0,1);
        rows.Controls.Add(presetSlots,1,1);
        rows.Controls.Add(new Label {Text="预设名称",AutoSize=true,Anchor=AnchorStyles.Left},0,2);
        rows.Controls.Add(presetName,1,2);
        var actions=new FlowLayoutPanel {Dock=DockStyle.Top,AutoSize=true,Margin=new Padding(0,12,0,12)};
        var load=new Button {Text="载入到表单",AutoSize=true,Padding=new Padding(10,4,10,4)};
        var save=new Button {Text="保存当前表单到预设",AutoSize=true,Padding=new Padding(10,4,10,4)};
        load.Click+=(s,e)=>RunPresetAction(LoadPreset);
        save.Click+=(s,e)=>RunPresetAction(SavePreset);
        actions.Controls.Add(load);actions.Controls.Add(save);
        rows.Controls.Add(actions,1,3);
        rows.Controls.Add(presetStatus,0,4);rows.SetColumnSpan(presetStatus,2);
        presetSlots.SelectedIndexChanged+=(s,e)=>{
            int index=presetSlots.SelectedIndex;
            if(index<0)return;
            presetName.Text="预设 "+(index+1);
            presetStatus.Text="此位置尚未保存。";
            RunPresetAction(()=>{
                var preset=presets.Load(index,schema);
                if(preset==null)return;
                presetName.Text=preset.Name;
                presetStatus.Text="已保存，可载入到表单。";
            });
        };
        page.Controls.Add(rows);
        return page;
    }
    void RunPresetAction(Action action) {
        try { action(); }
        catch(Exception ex) { presetStatus.Text=ex.Message; }
    }
    void RefreshPresetSlots(int selected) {
        presetSlots.Items.Clear();
        for(int index=0;index<PresetStore.Count;index++) {
            string label="（空）";
            try { var p=presets.Load(index,schema);if(p!=null)label=p.Name; }
            catch(Exception) { label="（读取失败）"; }
            presetSlots.Items.Add((index+1)+" · "+label);
        }
        presetSlots.SelectedIndex=selected;
    }
    void LoadPreset() {
        if(!loaded)throw new Exception("请先正确读取当前配置。");
        var preset=presets.Load(presetSlots.SelectedIndex,schema);
        if(preset==null)throw new Exception("此位置尚未保存预设。");
        if(dirty && MessageBox.Show(this,"载入预设会替换当前表单中未保存的修改。继续？","载入预设",
            MessageBoxButtons.YesNo,MessageBoxIcon.Question)!=DialogResult.Yes)return;
        Populate(preset.Values);
        Changed();
        presetStatus.Text="已载入“"+preset.Name+"”。点击底部“保存配置”写入游戏配置。";
    }
    void SavePreset() {
        if(!loaded)throw new Exception("请先正确读取当前配置。");
        int index=presetSlots.SelectedIndex;
        if(presets.Exists(index) && MessageBox.Show(this,"替换此位置已保存的预设？","保存预设",
            MessageBoxButtons.YesNo,MessageBoxIcon.Question)!=DialogResult.Yes)return;
        presets.Save(index,presetName.Text,ReadForm(),schema);
        RefreshPresetSlots(index);
        presetStatus.Text="预设“"+presetName.Text+"”已保存。";
    }
    void Changed() { if(!loading){dirty=true;status.Text="有未保存的修改。保存前请退出游戏和 MOD 管理器。";} }
    void Populate(Dictionary<string,object> values) {
        loading=true;
        foreach(var f in schema) {
            object v=ConfigData.FormValue(values,f);
            if(f.Boolean)((CheckBox)inputs[f.Key]).Checked=f.DisplayBool(v==null?f.DefaultBool:(bool)v);
            else if(f.Choices!=null)((ComboBox)inputs[f.Key]).SelectedIndex=Array.IndexOf(f.Choices,v==null?f.DefaultChoice:(string)v);
            else ((NumericUpDown)inputs[f.Key]).Value=v==null?f.Default:ConfigData.Number(v);
        }
        loading=false;
    }
    void Reload() {
        if(dirty && MessageBox.Show(this,"放弃未保存的修改并重新读取？","重新读取",MessageBoxButtons.YesNo)!=DialogResult.Yes)return;
        loaded=false;store.Load(schema);loaded=true;Populate(store.Data);dirty=false;
        location.Text="配置文件："+store.PathName;
        status.Text="游戏内已保存的选项优先生效；此处为备用配置。"+(store.Managed?"保存时同步管理器副本；请先退出游戏和管理器。":"保存前请退出游戏和 MOD 管理器。");
    }
    void Defaults() {
        if(!loaded)throw new Exception("请先修正配置文件并重新读取。原文件不会被自动覆盖。");
        Populate(null);Changed();
    }
    Dictionary<string,object> ReadForm() {
        var values=new Dictionary<string,object>();
        foreach(var f in schema) {
            if(f.Boolean)values[f.Key]=f.DisplayBool(((CheckBox)inputs[f.Key]).Checked);
            else if(f.Choices!=null)values[f.Key]=f.Choices[((ComboBox)inputs[f.Key]).SelectedIndex];
            else values[f.Key]=((NumericUpDown)inputs[f.Key]).Value;
        }
        return values;
    }
    void Save() {
        if(!loaded)throw new Exception("配置尚未正确读取，不能保存。");
        var values=new Dictionary<string,object>(store.Data);
        foreach(var pair in ReadForm())values[pair.Key]=pair.Value;
        string backup=store.Save(values,schema,true);dirty=false;
        status.Text="已保存；重启游戏后生效。"+(store.Managed?"管理器副本已同步。":"")+"原配置已备份。";
        MessageBox.Show(this,"配置已保存，重启游戏后生效。\n备份目录："+backup,"保存成功",MessageBoxButtons.OK,MessageBoxIcon.Information);
    }
}
internal static class Program {
    [STAThread] static int Main(string[] args) {
        try {
            if(args.Length==2 && args[0]=="--self-test")return SelfTest.Run(args[1]);
            Application.EnableVisualStyles();Application.SetCompatibleTextRenderingDefault(false);
            string root=Path.GetFullPath(Path.Combine(ConfigData.BaseDir,".."));
            bool alternateRoot=args.Length==2 && args[0]=="--config-root";
            if(alternateRoot)root=Path.GetFullPath(args[1]);
            string bundledPresets=Path.Combine(root,"配置工具","presets");
            var presets=alternateRoot?new PresetStore(Path.Combine(root,"presets"),bundledPresets):PresetStore.ForCurrentUser(bundledPresets);
            Application.Run(new Editor(root,presets));return 0;
        } catch(Exception e) {
            if(args.Length==2 && args[0]=="--self-test")File.WriteAllText(Path.Combine(args[1],"self-test-error.txt"),e.ToString(),Encoding.UTF8);
            else MessageBox.Show(e.Message,"灵蛇软剑配置工具",MessageBoxButtons.OK,MessageBoxIcon.Error);
            return 1;
        }
    }
}
