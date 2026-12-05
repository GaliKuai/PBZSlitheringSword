using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;
internal static class SelfTest {
    internal static int Run(string directory){
        Directory.CreateDirectory(directory);var checks=new List<string>();
        Action<bool,string> check=(ok,name)=>{if(!ok)throw new Exception(name);checks.Add(name);};
        Action<Action,string> rejects=(fn,name)=>{bool failed=false;try{fn();}catch{failed=true;}check(failed,name);};
        var schema=ConfigData.Schema();check(schema.Length==25,"GUI覆盖全部25项数值");
        foreach(var text in new[]{"[]","null","1","{\"a\":1,\"a\":2}","{\"a\":{\"x\":1,\"x\":2}}","{\"a\":1,}","{a:1}","{\"a\":NaN}","{\"a\":1e999}","{\"a\":01}","{\"a\":1} true","{\"a\":\"\\uD800\"}"})
            rejects(()=>ConfigData.Object(text),"拒绝非法JSON "+text);
        foreach(var f in schema){
            foreach(object bad in new object[]{true,"1",null,f.Min-1,f.Max+1}){
                var data=new Dictionary<string,object>();data[f.Key]=bad;
                rejects(()=>ConfigData.Validate(data,schema),"拒绝非法数值 "+f.Key+" "+(bad??"null"));
            }
        }
        string root=Path.Combine(directory,"standalone");Directory.CreateDirectory(root);
        var store=new ConfigStore(root);store.Load(schema);var data1=new Dictionary<string,object>();
        foreach(var f in schema)data1[f.Key]=f.Default;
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
        File.WriteAllText(Path.Combine(directory,"self-test.json"),ConfigData.Json.Serialize(new{passed=true,count=checks.Count,checks=checks}),new UTF8Encoding(false));return 0;
    }
}
