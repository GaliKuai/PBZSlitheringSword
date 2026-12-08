using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;
using System.Threading;
internal static class SelfTest {
    internal static int Run(string directory){
        directory=Path.GetFullPath(directory);
        Directory.CreateDirectory(directory);var checks=new List<string>();
        Action<bool,string> check=(ok,name)=>{if(!ok)throw new Exception(name);checks.Add(name);};
        Action<Action,string> rejects=(fn,name)=>{bool failed=false;try{fn();}catch{failed=true;}check(failed,name);};
        var schema=ConfigData.Schema();check(schema.Length==27,"GUI覆盖全部27项配置");
        foreach(var text in new[]{"[]","null","1","{\"a\":1,\"a\":2}","{\"a\":{\"x\":1,\"x\":2}}","{\"a\":1,}","{a:1}","{\"a\":NaN}","{\"a\":1e999}","{\"a\":01}","{\"a\":1} true","{\"a\":\"\\uD800\"}"})
            rejects(()=>ConfigData.Object(text),"拒绝非法JSON "+text);
        foreach(var f in schema){
            foreach(object bad in f.Boolean?new object[]{1,"true",null}:new object[]{true,"1",null,f.Min-1,f.Max+1}){
                var data=new Dictionary<string,object>();data[f.Key]=bad;
                rejects(()=>ConfigData.Validate(data,schema),"拒绝非法数值 "+f.Key+" "+(bad??"null"));
            }
        }
        string root=Path.Combine(directory,"standalone");Directory.CreateDirectory(root);
        var store=new ConfigStore(root);store.Load(schema);var data1=new Dictionary<string,object>();
        foreach(var f in schema)data1[f.Key]=f.Boolean?(object)f.DefaultBool:f.Default;
        data1["未来字段"]=new Dictionary<string,object>{{"nested",new object[]{"保留",true,2}}};
        store.Save(data1,schema,false);check(File.Exists(store.PathName),"缺文件真实保存");
        store.Load(schema);store.Data["goldMultiplier"]=4m;store.Save(store.Data,schema,false);
        var round=ConfigData.Read(store.PathName);check(ConfigData.Number(round["goldMultiplier"])==4m && round.ContainsKey("未来字段"),"保存重读及未知嵌套字段保留");
        check(Directory.GetFiles(Path.Combine(root,"config-backups")).Length>0,"存在原始字节备份");
        store.Load(schema);File.AppendAllText(store.PathName," ");byte[] conflict=File.ReadAllBytes(store.PathName);
        rejects(()=>store.Save(data1,schema,false),"外部变更阻止覆盖");
        check(conflict.SequenceEqual(File.ReadAllBytes(store.PathName)),"冲突后原文件不变");
        File.WriteAllText(store.PathName,"{\"goldMultiplier\":true}");rejects(()=>store.Load(schema),"错误类型配置不可保存");
        var presets=new PresetStore(Path.Combine(directory,"presets"));presets.Save(0,"测试方案",data1,schema);
        check(presets.Load(0,schema).Name=="测试方案","预设真实保存重读");
        string managedRoot=Path.Combine(directory,"managed");Directory.CreateDirectory(Path.Combine(managedRoot,"配置工具"));
        string catalogPath=Path.Combine(directory,"mods.json"),id="abcdef123456";
        string deployed=Path.Combine(directory,"game","PBZSlitheringSword","config.json");
        string library=Path.Combine(directory,"library",id,"Ue4ssMods","PBZSlitheringSword","config.json");
        Directory.CreateDirectory(Path.GetDirectoryName(deployed));Directory.CreateDirectory(Path.GetDirectoryName(library));
        byte[] initial=ConfigData.Encode(data1);File.WriteAllBytes(deployed,initial);File.WriteAllBytes(library,initial);
        var file=new Dictionary<string,object>{{"fileName","PBZSlitheringSword/config.json"},{"target","Ue4ssMods"},
            {"deployedPath",deployed},{"size",initial.Length},{"sha256",ConfigData.Hash(initial)}};
        var item=new Dictionary<string,object>{{"id",id},{"enabled",true},{"files",new object[]{file}}};
        var catalog=new Dictionary<string,object>{{"mods",new object[]{item}},{"unrelated","保留"}};
        File.WriteAllBytes(catalogPath,ConfigData.Encode(catalog));
        File.WriteAllBytes(Path.Combine(managedRoot,"配置工具","manager.local.json"),ConfigData.Encode(
            new Dictionary<string,object>{{"catalog",catalogPath},{"modId",id}}));
        var managed=new ConfigStore(managedRoot);managed.Load(schema);managed.Save(data1,schema,false);
        check(File.ReadAllBytes(deployed).SequenceEqual(File.ReadAllBytes(library)),"启用状态同步游戏与管理器配置");
        check(ConfigData.Read(catalogPath)["unrelated"].Equals("保留"),"保留管理器无关字段");
        byte[] beforeGame=File.ReadAllBytes(deployed),beforeLibrary=File.ReadAllBytes(library),beforeCatalog=File.ReadAllBytes(catalogPath);
        managed.Load(schema);var changed=new Dictionary<string,object>(data1);changed["goldMultiplier"]=6m;
        using(var locked=new FileStream(library,FileMode.Open,FileAccess.Read,FileShare.Read))
            rejects(()=>managed.Save(changed,schema,false),"第二目标替换失败触发回滚");
        check(beforeGame.SequenceEqual(File.ReadAllBytes(deployed)) && beforeLibrary.SequenceEqual(File.ReadAllBytes(library))
            && beforeCatalog.SequenceEqual(File.ReadAllBytes(catalogPath)),"多目标失败后恢复配置及清单原字节");
        managed.Load(schema);
        byte[] external=ConfigData.Encode(new Dictionary<string,object>{{"goldMultiplier",7m}});
        managed.TransactionObserver=(phase,path)=>{if(phase=="staged")File.WriteAllBytes(deployed,external);};
        rejects(()=>managed.Save(changed,schema,false),"暂存期间并发修改阻止提交");
        check(external.SequenceEqual(File.ReadAllBytes(deployed))&&beforeLibrary.SequenceEqual(File.ReadAllBytes(library)),"并发修改及未提交库均保留");
        File.WriteAllBytes(deployed,beforeGame);managed.Load(schema);
        managed.TransactionObserver=(phase,path)=>{
            if(phase=="committed"&&path==deployed){File.WriteAllBytes(deployed,external);throw new IOException("下一目标故障");}
        };
        rejects(()=>managed.Save(changed,schema,false),"提交后外部修改与回滚交错");
        check(external.SequenceEqual(File.ReadAllBytes(deployed)),"回滚不覆盖第三方当前版本");
        File.WriteAllBytes(deployed,beforeGame);managed.Load(schema);
        var competitor=new ConfigStore(managedRoot);competitor.Load(schema);bool competingRejected=false;
        managed.TransactionObserver=(phase,path)=>{
            if(phase!="staged")return;
            var worker=new Thread(()=>{try{competitor.Save(changed,schema,false);}catch(IOException){competingRejected=true;}});
            worker.Start();worker.Join();
        };
        managed.Save(data1,schema,false);managed.TransactionObserver=null;
        check(competingRejected,"另一配置线程共享目标互斥拒绝并发保存");
        check(beforeGame.SequenceEqual(File.ReadAllBytes(deployed))&&beforeLibrary.SequenceEqual(File.ReadAllBytes(library)),"互斥测试后同步字节正确");
        item["enabled"]=false;File.WriteAllBytes(catalogPath,ConfigData.Encode(catalog));
        managed.Load(schema);managed.Save(changed,schema,false);
        check(beforeGame.SequenceEqual(File.ReadAllBytes(deployed)) && ConfigData.Number(ConfigData.Read(library)["goldMultiplier"])==6m,
            "禁用状态只更新管理器库不复装游戏");
        var savedCatalog=ConfigData.Read(catalogPath);
        var savedItem=(Dictionary<string,object>)((object[])savedCatalog["mods"])[0];
        var savedFile=(Dictionary<string,object>)((object[])savedItem["files"])[0];
        check(!(bool)savedItem["enabled"] && (string)savedFile["sha256"]==ConfigData.Hash(File.ReadAllBytes(library)),"禁用状态及清单哈希一致");
        File.WriteAllText(Path.Combine(directory,"self-test.json"),ConfigData.Json.Serialize(new{passed=true,count=checks.Count,checks=checks}),new UTF8Encoding(false));return 0;
    }
}
