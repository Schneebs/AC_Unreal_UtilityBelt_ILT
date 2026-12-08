using System;
using System.IO;
using System.Linq;
using UBManager;
// Retail gear baselines land where the Lua plugin looks for them (profiles group r_gear, file named by
// settings.profile_file_key), and files the client used to keep under GearBaselines move into the plugin's own groups.
internal static class ManagerGearImport
{
    private static void Put(string root,string path,string content)
    {
        var file=Path.Combine(root,path);
        Directory.CreateDirectory(Path.GetDirectoryName(file));
        File.WriteAllText(file,content);
    }
    private static void Check(bool ok,string what) { if(!ok) throw new Exception("FAIL: "+what); Console.WriteLine("ok   "+what); }
    public static int Main()
    {
        var root=Path.Combine(Path.GetFullPath(Path.GetTempPath()),"UBManager-GearImport-"+Guid.NewGuid().ToString("N"));
        try
        {
            // the same name the Lua tests print for this character: InfiniteLeaftide-Gear_tester-a61bd94e
            const string Key="InfiniteLeaftide-Gear_tester-a61bd94e";
            var retail=Path.Combine(root,"retail");
            Put(retail,@"InfiniteLeaftide\Gear tester\gear-baseline.json",
                "{\"Schema\":1,\"World\":\"InfiniteLeaftide\",\"Character\":\"Gear tester\",\"Revision\":4,\"Pieces\":[{\"ObjectId\":10,\"ObjectClass\":4,\"EquippedSlots\":262144,\"Name\":\"Ring\",\"Format\":1,\"RawUse\":\"Modifiers:\\n- Damage Rating +20\"}]}");
            var target=new ClientTarget {ClientPluginsDir=Path.Combine(root,"client")};
            var profiles=Path.Combine(target.ClientPluginsDir,"Profiles","utilitybelt");
            Put(profiles,@"GearBaselines\InfiniteLeaftide\Gear tester\gear-baseline.json","{\"schema\":1,\"revision\":2,\"server\":\"InfiniteLeaftide\",\"character\":\"Gear tester\",\"pieces\":[{\"id\":10,\"object_class\":4,\"equipped_slot\":262144,\"name\":\"Ring\"}]}");
            // a baseline the plugin would reject stays behind, so it can't hide an r_gear file
            Put(profiles,@"GearBaselines\InfiniteLeaftide\Owner only\gear-baseline.json","{\"schema\":1,\"revision\":2}");
            Put(profiles,@"GearBaselines\InfiniteLeaftide\Gear tester\gear-baseline.json.bak","{\"schema\":1,\"revision\":1,\"server\":\"InfiniteLeaftide\",\"character\":\"Gear tester\",\"pieces\":[{\"id\":10,\"object_class\":4,\"equipped_slot\":262144,\"name\":\"Ring\"}]}");
            Put(profiles,@"GearBaselines\InfiniteLeaftide\Gear tester\gear-upgrade-history.json","{\"revision\":3,\"rows\":[],\"tokens\":[]}");
            Put(profiles,@"GearBaselines\InfiniteLeaftide\Broken\gear-upgrade-history.json","{not json");
            var library=target.LibraryDir("utilitybelt");
            Put(library,@"gear_history\InfiniteLeaftide-Broken-placeholder.json","{}");
            var notes=RetailImporter.Import(RetailImporter.Scan(retail),target,null,null);

            var imported=Path.Combine(library,"r_gear",Key+".json");
            Check(File.Exists(imported),"retail baseline written flat as r_gear/<profile key>.json");
            var text=File.ReadAllText(imported);
            Check(text.Contains("\"source\"")&&text.Contains("retail")&&text.Contains("Gear tester"),"imported baseline keeps source and owner");
            Check(!Directory.Exists(Path.Combine(library,"r_gear","worlds")),"no nested worlds folder");
            Check(File.ReadAllText(Path.Combine(library,"gear_baseline",Key+".json")).Contains("\"revision\":2"),"native baseline moved into gear_baseline");
            Check(File.ReadAllText(Path.Combine(library,"gear_baseline",Key+"-bak.json")).Contains("\"revision\":1"),"native backup moved beside it");
            Check(File.Exists(Path.Combine(library,"gear_history",Key+".json")),"upgrade history moved into gear_history");
            Check(notes.Exists(n=>n.Contains("Broken")),"unreadable old file skipped with a note");
            Check(notes.Exists(n=>n.Contains("Owner only"))&&!Directory.GetFiles(Path.Combine(library,"gear_baseline"),"*Owner_only*").Any(),"baseline the plugin would reject left behind with a note");

            // a second run never overwrites what the plugin has saved since
            File.WriteAllText(Path.Combine(library,"gear_baseline",Key+".json"),"{\"schema\":1,\"revision\":9}");
            RetailImporter.Import(RetailImporter.Scan(retail),target,null,null);
            Check(File.ReadAllText(Path.Combine(library,"gear_baseline",Key+".json")).Contains("\"revision\":9"),"existing library file wins");
            Check(File.Exists(Path.Combine(profiles,@"GearBaselines\InfiniteLeaftide\Gear tester\gear-baseline.json")),"originals left in place");
            Console.WriteLine("ManagerGearImport passed");
            return 0;
        }
        catch(Exception e) { Console.WriteLine(e.Message); return 1; }
        finally { try { Directory.Delete(root,true); } catch(IOException) {} }
    }
}
