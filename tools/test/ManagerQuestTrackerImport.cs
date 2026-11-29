using System;
using System.IO;
using System.Collections.Generic;
using System.Linq;
using UBManager;
internal static class QuestImportTest
{
    public static void Main()
    {
        string root=Path.Combine(Path.GetTempPath(),"UBQuestImport-"+Guid.NewGuid().ToString("N"));
        string source=Path.Combine(root,"input"),account=Path.Combine(source,"synthetic-account"),dest=Path.Combine(root,"store");
        Directory.CreateDirectory(account);
        try
        {
            var worlds=new Dictionary<string,List<string>>(StringComparer.OrdinalIgnoreCase);
            foreach(var n in new[]{"Ready","NoTimer","Bad","Elsewhere","WrongType"})worlds[n]=new List<string>{n=="Elsewhere"?"World B":"World A"};
            worlds["Ambiguous"]=new List<string>{"World A","World B"};
            var at=DateTime.UtcNow.AddDays(-5);
            Action<string,string> put=(n,data)=>{var file=Path.Combine(account,n+".quests.json");File.WriteAllText(file,data);File.SetLastWriteTimeUtc(file,at);};
            string flag="killtaskspectralarcherscompleted0812";
            put("Ready","[null,{},{\"key\":null},{\"key\":\""+flag+"\",\"maxSolves\":\"1\",\"canBeCompletedOn\":73000}]");
            put("NoTimer","[{\"key\":\""+flag+"\",\"maxSolves\":\"1\"}]");
            put("Bad","[this is not json");put("WrongType","{}");put("Ambiguous","[]");put("Elsewhere","[]");put("Unmapped","[]");
            var notes=new List<string>(); Action import=()=>QuestTrackerImporter.Import(source,dest,worlds,new[]{"World A"},notes);
            import();var files=Directory.GetFiles(dest,"*.json",SearchOption.AllDirectories);
            if(files.Length!=2||!notes[0].Contains("2 unreadable"))throw new Exception("Invalid or ambiguous snapshots passed: "+string.Join(",",notes));
            var timed=files.First(f=>Json.Get(Json.ReadObjectFile(f),"character")=="Ready");
            var untimed=files.First(f=>f!=timed);
            var before=File.ReadAllText(timed);
            var rows=Json.GetObject(Json.ReadObjectFile(timed),"rows");var one=Json.GetObject(rows,flag);
            if(rows.Count!=1||Convert.ToInt64(one["script_ready_at"])!=73000||Json.GetObject(Json.GetObject(Json.ReadObjectFile(untimed),"rows"),flag).ContainsKey("script_ready_at"))throw new Exception("Timer or null records");
            File.SetLastWriteTimeUtc(timed,at.AddHours(2));put("Ready","[]");import();
            if(File.ReadAllText(timed)!=before)throw new Exception("Newer snapshot overwritten");
            Console.WriteLine("Historical import passed synthetic account, world, null, timer, invalid-file, and freshness checks.");
        }
        finally{Directory.Delete(root,true);}
    }
}
