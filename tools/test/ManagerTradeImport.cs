using System;
using System.IO;
using UBManager;
internal static class ManagerTradeImport
{
    private static void Put(string root,string path,string content)
    {
        var file=Path.Combine(root,path);
        Directory.CreateDirectory(Path.GetDirectoryName(file));
        File.WriteAllText(file,content);
    }
    public static void Main()
    {
        var temp=Path.GetFullPath(Path.GetTempPath());
        var root=Path.Combine(temp,"UBManager-TradeImport-"+Guid.NewGuid().ToString("N"));
        try
        {
            var retail=Path.Combine(root,"retail");
            Put(retail,@"autotrade\Collector.utl","global");
            Put(retail,@"World A\autotrade\autoAcceptList.json","[\"^Collector$\"]");
            Put(retail,@"World A\autotrade\Collector.utl","server");
            Put(retail,@"World A\Mage\autotrade\Collector.utl","char");
            Put(retail,@"World B\Other\autotrade\Collector.utl","excluded");
            var target=new ClientTarget {ClientPluginsDir=Path.Combine(root,"client")};
            RetailImporter.Import(RetailImporter.Scan(retail),target,null,new[]{"World A"});
            var library=Path.Combine(target.LibraryDir("utilitybelt"),"r_trade");
            if(File.ReadAllText(Path.Combine(library,@"worlds\World A\shared\autoAcceptList.json"))!="[\"^Collector$\"]"
                ||File.ReadAllText(Path.Combine(library,@"shared\Collector.utl"))!="global"
                ||File.ReadAllText(Path.Combine(library,@"worlds\World A\shared\Collector.utl"))!="server"
                ||File.ReadAllText(Path.Combine(library,@"worlds\World A\characters\Mage\Collector.utl"))!="char"
                ||Directory.Exists(Path.Combine(library,@"worlds\World B"))) throw new Exception("AutoTrade import scope mismatch");
            File.Delete(Path.Combine(retail,@"World A\Mage\autotrade\Collector.utl"));
            RetailImporter.Import(RetailImporter.Scan(retail),target,null,new[]{"World A"});
            if(File.Exists(Path.Combine(library,@"worlds\World A\characters\Mage\Collector.utl")))
                throw new Exception("Removed rule survived reimport");
            Console.WriteLine("AutoTrade global, server, character, selected-world and reimport checks passed.");
        }
        finally
        {
            if(Directory.Exists(root) && Path.GetDirectoryName(Path.GetFullPath(root)).TrimEnd(Path.DirectorySeparatorChar)
                .Equals(temp.TrimEnd(Path.DirectorySeparatorChar),StringComparison.OrdinalIgnoreCase))Directory.Delete(root,true);
        }
    }
}
