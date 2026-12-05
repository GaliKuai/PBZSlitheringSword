using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Windows.Forms;

internal sealed class RecorderSwitch : Form {
    readonly string root;
    readonly Label status=new Label { AutoSize=true, Font=new Font("Microsoft YaHei UI",12,FontStyle.Bold) };
    readonly Label hint=new Label { AutoSize=true, MaximumSize=new Size(460,0) };
    readonly Button enable=new Button { Text="启用录制器", Width=145, Height=38 };
    readonly Button disable=new Button { Text="停用录制器", Width=145, Height=38 };
    readonly Timer timer=new Timer { Interval=1500 };
    string Marker { get { return Path.Combine(root,"enabled.txt"); } }
    internal RecorderSwitch(string modRoot) {
        root=Path.GetFullPath(modRoot);
        Text="影之刃零 · Hook录制器开关";Font=new Font("Microsoft YaHei UI",10);
        ClientSize=new Size(510,310);FormBorderStyle=FormBorderStyle.FixedDialog;MaximizeBox=false;
        StartPosition=FormStartPosition.CenterScreen;
        var layout=new FlowLayoutPanel { Dock=DockStyle.Fill,Padding=new Padding(23),FlowDirection=FlowDirection.TopDown,WrapContents=false };
        layout.Controls.Add(status);
        layout.Controls.Add(new Label { Text="游戏内：[ 开始录制　] 停止录制",AutoSize=true,Margin=new Padding(0,18,0,8) });
        layout.Controls.Add(hint);
        var actions=new FlowLayoutPanel { AutoSize=true,Margin=new Padding(0,20,0,8) };
        actions.Controls.Add(enable);actions.Controls.Add(disable);layout.Controls.Add(actions);
        var files=new FlowLayoutPanel { AutoSize=true };
        var recordings=new Button {Text="打开录制文件夹",AutoSize=true};
        var keys=new Button {Text="热键设置",AutoSize=true};
        recordings.Click+=(s,e)=>Run(()=>{
            string path=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"PBZHookRecorder");
            Directory.CreateDirectory(path);Process.Start("explorer.exe","\""+path+"\"");
        });
        keys.Click+=(s,e)=>Run(()=>Process.Start(Path.Combine(root,"配置工具","录制热键配置.exe")));
        files.Controls.Add(recordings);files.Controls.Add(keys);layout.Controls.Add(files);Controls.Add(layout);
        enable.Click+=(s,e)=>Run(()=>SetEnabled(true));disable.Click+=(s,e)=>Run(()=>SetEnabled(false));
        timer.Tick+=(s,e)=>RefreshState();timer.Start();Shown+=(s,e)=>RefreshState();
        FormClosed+=(s,e)=>timer.Dispose();
    }
    void Run(Action action) {try{action();RefreshState();}catch(Exception e){MessageBox.Show(this,e.Message,"录制器开关",MessageBoxButtons.OK,MessageBoxIcon.Information);} }
    void RefreshState() {
        bool installed=File.Exists(Path.Combine(root,"Scripts","main.lua"));bool on=File.Exists(Marker);
        status.Text=installed?(on?"当前状态：已启用":"当前状态：已停用"):"当前状态：未找到录制器";
        status.ForeColor=on?Color.DarkGreen:Color.DimGray;
        hint.Text="开关用于控制游戏启动时是否加载录制器。\n请退出游戏及 MOD 管理器后切换，下次启动生效。\n停用不会删除录制、候选或热键设置。";
        enable.Enabled=installed&&!on;disable.Enabled=installed&&on;
    }
    void SetEnabled(bool value) {
        if(Process.GetProcessesByName("PBZ").Length>0 || Process.GetProcessesByName("UEModManager").Length>0)
            throw new Exception("请先退出影之刃零和 MOD 管理器，再切换录制器开关。当前状态未改变。");
        string owner=Path.Combine(root,"pbz-hook-recorder.txt");
        if(!File.Exists(owner)||File.ReadAllText(owner)!="Codex PBZHookRecorder")
            throw new Exception("录制器归属标记不匹配，未修改任何文件。");
        if(value){using(var f=new FileStream(Marker,FileMode.OpenOrCreate,FileAccess.Write,FileShare.Read)){} }
        else if(File.Exists(Marker))File.Delete(Marker);
        if(File.Exists(Marker)!=value)throw new Exception("开关状态读回失败。");
        RefreshState();
    }
    [STAThread] static void Main() {
        Application.EnableVisualStyles();Application.SetCompatibleTextRenderingDefault(false);
        Application.Run(new RecorderSwitch(@"E:\SteamLibrary\steamapps\common\PBZ\platform\steam\ue4ss\Mods\PBZHookRecorder"));
    }
}
