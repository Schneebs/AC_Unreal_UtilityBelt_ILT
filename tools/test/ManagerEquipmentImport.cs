using System;
using System.IO;
using UBManager;

internal static class ManagerEquipmentImport
{
    static void Put(string path,string value)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(path));
        File.WriteAllText(path,value);
    }

    static void Expect(string path,string value)
    {
        if(File.ReadAllText(path)!=value) throw new Exception("Unexpected contents: "+path);
    }

    public static void Main()
    {
        var root=Directory.CreateDirectory(Path.Combine(Path.GetTempPath(),"UBManagerEquipment-"+Guid.NewGuid().ToString("N"))).FullName;
        try
        {
            var retail=Path.Combine(root,"retail");
            var target=new ClientTarget { ClientPluginsDir=Path.Combine(root,"client") };
            var library=target.LibraryDir("utilitybelt");
            var gear=Path.Combine(library,@"r_equip\worlds\World A\characters\Mage");
            var source=Path.Combine(retail,@"World A\Mage\equip");
            Put(Path.Combine(gear,"Mine.utl"),"new suit");
            Put(Path.Combine(gear,"Collision.utl"),"local suit");
            foreach(var name in new[]{"Collision","Edited","Update","Removed"}) Put(Path.Combine(source,name+".utl"),"retail");
            Put(Path.Combine(retail,@"itemgiver\Shared.utl"),"shared");
            Put(Path.Combine(retail,@"OnlyWorld\itemgiver\World.utl"),"world");
            Put(Path.Combine(retail,@"OnlyWorld\OnlyCharacter\itemgiver\Character.utl"),"character");
            Put(Path.Combine(retail,@"Outside\Elsewhere\itemgiver\Other.utl"),"excluded");
            Action import=()=>RetailImporter.Import(RetailImporter.Scan(retail),target,null,new[]{"World A","OnlyWorld"});
            import();
            Expect(Path.Combine(gear,"Update.utl"),"retail");
            Put(Path.Combine(gear,"Edited.utl"),"my edit");
            Put(Path.Combine(source,"Update.utl"),"new retail");
            File.Delete(Path.Combine(source,"Removed.utl"));
            import();
            Expect(Path.Combine(gear,"Edited.utl"),"my edit");
            Expect(Path.Combine(gear,"Collision.utl"),"local suit");
            Expect(Path.Combine(gear,"Mine.utl"),"new suit");
            Expect(Path.Combine(gear,"Update.utl"),"new retail");
            if(File.Exists(Path.Combine(gear,"Removed.utl")))throw new Exception("Stale imported equipment");
            var giver=Path.Combine(library,"r_itemgiver");
            Expect(Path.Combine(giver,@"shared\Shared.utl"),"shared");
            Expect(Path.Combine(giver,@"worlds\OnlyWorld\shared\World.utl"),"world");
            Expect(Path.Combine(giver,@"worlds\OnlyWorld\characters\OnlyCharacter\Character.utl"),"character");
            if(Directory.Exists(Path.Combine(giver,@"worlds\Outside")))throw new Exception("Unexpected excluded world");
            Console.WriteLine("Equipment preservation, retail update/pruning and scoped ItemGiver checks passed.");
        }
        finally { Directory.Delete(root,true); }
    }
}
