using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Linq;
using UBManager;

// Compile with the manager's ClientLocator, PluginInstaller and Json sources.
internal static class ManagerPermissionUpgrade
{
    private static void Check(bool ok, string message)
    {
        if (!ok) throw new Exception(message);
    }

    private static string Package(string root, string version, string permissions, string apiField = "\"api\":2,")
    {
        var zip = Path.Combine(root, version + ".zip");
        using (var archive = ZipFile.Open(zip, ZipArchiveMode.Create))
        {
            using (var writer = new StreamWriter(archive.CreateEntry("utilitybelt/plugin.json").Open()))
                writer.Write("{" + apiField + "\"id\":\"utilitybelt\",\"version\":\"" + version + "\",\"permissions\":[" + permissions + "]}");
            using (var writer = new StreamWriter(archive.CreateEntry("utilitybelt/main.lua").Open()))
                writer.Write("return function() end");
        }
        return zip;
    }

    public static void Main()
    {
        var temp = Path.GetFullPath(Path.GetTempPath());
        var root = Path.Combine(temp, "UBManager-PermissionTest-" + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(root);
        try
        {
            var target = new ClientTarget { ClientPluginsDir = root };
            var settings = Path.Combine(root, "settings.json");
            const string grant = "{\"utilitybelt\":\"enabled:chat,data\",\"other_plugin\":\"enabled:ui\"}";
            File.WriteAllText(settings, grant);
            var log = new List<string>();
            PluginInstaller.InstallFromZip(target, Package(root, "1.0.0", "\"data\",\"chat\""), log.Add);
            Check(PluginInstaller.PermissionReviewMessage(target) == null, "Permission order alone must not require review.");
            PluginInstaller.InstallFromZip(target, Package(root, "1.1.0", "\"data\",\"chat\",\"identify\""), log.Add);
            Check(log.Any(s => s.Contains("Newly requested: identify.")), "Changed grants must be explained after upgrade.");
            Check(PluginInstaller.InstalledVersion(target) == "1.1.0", "The updated plugin must remain installed.");
            Check(File.ReadAllText(settings) == grant, "Upgrade must preserve all saved grants byte for byte.");
            int invalid = 0;
            foreach (var api in new[] { "", "\"api\":3,", "\"api\":\"2\",", "\"api\":2.5," })
            {
                var rejected = false;
                try { PluginInstaller.InstallFromZip(target, Package(root, "invalid" + ++invalid, "\"chat\"", api), log.Add); }
                catch (InvalidDataException) { rejected = true; }
                Check(rejected && PluginInstaller.InstalledVersion(target) == "1.1.0", "Incompatible manifest must preserve the installed version.");
                Check(File.ReadAllText(settings) == grant, "Rejected updates must preserve grants.");
            }
            PluginInstaller.Rollback(target, log.Add);
            Check(PluginInstaller.PermissionReviewMessage(target) == null && File.ReadAllText(settings) == grant,
                "Rollback to the approved permission set must require no new approval.");
            File.WriteAllText(settings, "{\"utilitybelt\":\"disabled\"}");
            Check(PluginInstaller.PermissionReviewMessage(target) == null, "An explicitly disabled plugin must stay disabled.");
            File.WriteAllText(settings, "[]");
            Check(PluginInstaller.PermissionReviewMessage(target) == null, "Malformed settings must not break manager refresh.");
            Console.WriteLine("Passed manager install, upgrade, rollback and permission persistence checks.");
        }
        finally
        {
            if (string.Equals(Path.GetDirectoryName(Path.GetFullPath(root)).TrimEnd(Path.DirectorySeparatorChar),
                temp.TrimEnd(Path.DirectorySeparatorChar), StringComparison.OrdinalIgnoreCase))
                Directory.Delete(root, true);
        }
    }
}
