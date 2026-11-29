using System;
using System.IO;
using System.Linq;
using UBManager;

internal static class ManagerLauncherTargets
{
    static void Check(bool test, string label) { if (!test) throw new Exception(label); Console.WriteLine(label); }
    public static void Main(string[] args)
    {
        if (args.Length == 1)
        {
            foreach (var t in ClientLocator.LauncherTargets(args[0])) Console.WriteLine(t);
            return;
        }
        string root = Path.Combine(Path.GetTempPath(), "UBLauncherTests-" + Guid.NewGuid().ToString("N"));
        string install = Path.Combine(root, "Program Files"), user = Path.Combine(root, "Custom User");
        Directory.CreateDirectory(install); Directory.CreateDirectory(user);
        try
        {
            File.WriteAllLines(Path.Combine(install, "AC-Unreal-UB-local.bat"), new[] {
                "rem -UserDir=\"" + user + "\"",
                "echo ACUnreal.exe -UserDir=\"" + user + "\"",
                "start \"simulation\" \"%~dp0ACUnreal\\Binaries\\Win64\\ACUnreal-UB-local.exe\" -nohmd -UserDir=\"" + user + "\" %*",
                @"ACUnreal.exe -UserDir=""%USERPROFILE%\profile""",
                "ACUnreal.exe -UserDir=\"" + user + "\" -UserDir=C:\\different",
                "ACUnreal.exe -Other=\"-UserDir=" + user + "\"",
                "start \"ignore\" tool.exe -UserDir=\"" + user + "\""
            });
            var targets = ClientLocator.LauncherTargets(install).ToList();
            Check(targets.Count==1 && ClientLocator.SamePath(targets[0].ClientPluginsDir, Path.Combine(user,"Saved","ClientPlugins")), "Actual launcher syntax resolves one explicit custom user directory");
            var standard = new ClientTarget { ClientPluginsDir=Path.Combine(install,"ACUnreal","Saved","ClientPlugins") };
            targets.Insert(0,standard);
            Check(ClientLocator.Preferred(targets,targets[1].ClientPluginsDir)==targets[1],"Saved launcher choice survives discovery refresh");
            Check(ClientLocator.Preferred(targets,null)==standard,"First launch retains normal installed-client default");
            string missing = Path.Combine(root,"temporarily missing");
            Check(ClientLocator.Preferred(targets,missing)==null,"Unavailable saved target cannot silently redirect install");
            var restored=new ClientTarget { ClientPluginsDir=missing }; targets.Add(restored);
            Check(ClientLocator.Preferred(targets,missing)==restored,"Previously missing target is restored when available");
        }
        finally { Directory.Delete(root,true); }
    }
}
