using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.RegularExpressions;
using Microsoft.Win32;

namespace UBManager
{
    /// <summary>An AC:Unreal client whose ClientPlugins folder UB Manager manages.</summary>
    internal sealed class ClientTarget
    {
        public string Label;
        public string ClientPluginsDir;   // ...\Saved\ClientPlugins
        public bool Detected;             // found automatically (vs. added by the player)

        public string InstalledDir => Path.Combine(ClientPluginsDir, "Installed");
        public string PluginDir(string id) => Path.Combine(InstalledDir, id);
        public string LibraryDir(string id) => Path.Combine(ClientPluginsDir, "Profiles", id, "Library");
        // Staging and backups live outside Installed: the client scans every folder
        // in Installed, and a second copy there would be a duplicate plugin ID.
        public string ManagerWorkDir => Path.Combine(ClientPluginsDir, "UBManager");

        public override string ToString() => Label + "  —  " + ClientPluginsDir;
    }

    internal static class ClientLocator
    {
        // Inno Setup AppId of the AC:Unreal installer (Unreal/Build/VR/Windows-Installer.iss).
        private const string InstallerKey = @"Software\Microsoft\Windows\CurrentVersion\Uninstall\{1A8CDD07-D4C5-4F9E-9788-08636A6D7C31}_is1";

        public static List<ClientTarget> Find(IEnumerable<string> extraFolders)
        {
            var found = new List<ClientTarget>();
            var local = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);

            // Installed client: Saved lives inside the install folder, at
            // <install>\ACUnreal\Saved (verified with v162: its log is written to
            // <install>\ACUnreal\Saved\Logs\ACUnreal.log). Default install: %LOCALAPPDATA%\Programs\ACUnreal.
            var installedLocation = ReadInstallLocation() ?? Path.Combine(local, "Programs", "ACUnreal");
            if (File.Exists(Path.Combine(installedLocation, "ACUnreal.exe")))
                found.Add(new ClientTarget
                {
                    Label = "AC:Unreal (installed)",
                    ClientPluginsDir = Path.Combine(installedLocation, "ACUnreal", "Saved", "ClientPlugins"),
                    Detected = true,
                });

            foreach (var launcher in LauncherTargets(installedLocation))
                if (!found.Any(t => SamePath(t.ClientPluginsDir, launcher.ClientPluginsDir))) found.Add(launcher);

            foreach (var folder in extraFolders ?? Enumerable.Empty<string>())
            {
                var target = FromFolder(folder);
                if (target != null && !found.Any(f => SamePath(f.ClientPluginsDir, target.ClientPluginsDir)))
                    found.Add(target);
            }
            return found;
        }

        /// <summary>Accepts a source checkout, its Unreal folder, a Saved folder or a ClientPlugins folder.</summary>
        public static ClientTarget FromFolder(string folder)
        {
            if (string.IsNullOrWhiteSpace(folder) || !Directory.Exists(folder)) return null;
            var full = Path.GetFullPath(folder).TrimEnd('\\', '/');
            if (Path.GetFileName(full).Equals("ClientPlugins", StringComparison.OrdinalIgnoreCase))
                return new ClientTarget { Label = "Custom", ClientPluginsDir = full };
            if (File.Exists(Path.Combine(full, "Unreal", "ACUnreal.uproject")))
                return new ClientTarget { Label = "Source build", ClientPluginsDir = Path.Combine(full, "Unreal", "Saved", "ClientPlugins") };
            if (File.Exists(Path.Combine(full, "ACUnreal.uproject")))
                return new ClientTarget { Label = "Source build", ClientPluginsDir = Path.Combine(full, "Saved", "ClientPlugins") };
            if (File.Exists(Path.Combine(full, "ACUnreal.exe")) && Directory.Exists(Path.Combine(full, "ACUnreal")))
                return new ClientTarget { Label = "Installed or packaged client", ClientPluginsDir = Path.Combine(full, "ACUnreal", "Saved", "ClientPlugins") };
            if (Directory.Exists(Path.Combine(full, "ClientPlugins")))
                return new ClientTarget { Label = "Custom", ClientPluginsDir = Path.Combine(full, "ClientPlugins") };
            return null;
        }

        internal static ClientTarget Preferred(IList<ClientTarget> targets, string selected)
        {
            if (string.IsNullOrWhiteSpace(selected)) return targets.FirstOrDefault();
            return targets.FirstOrDefault(t => SamePath(t.ClientPluginsDir, selected));
        }

        internal static IEnumerable<ClientTarget> LauncherTargets(string installation)
        {
            if (!Directory.Exists(installation)) yield break;
            string[] launchers;
            try { launchers = Directory.GetFiles(installation, "AC-Unreal*.bat"); }
            catch (IOException) { yield break; }
            catch (UnauthorizedAccessException) { yield break; }
            Array.Sort(launchers, StringComparer.OrdinalIgnoreCase);
            foreach (var file in launchers)
            {
                string[] lines;
                try
                {
                    if (new FileInfo(file).Length > 65536) continue;
                    lines = File.ReadAllLines(file);
                }
                catch (IOException) { continue; }
                catch (UnauthorizedAccessException) { continue; }
                foreach (var line in lines)
                {
                    var command = Regex.Match(line, @"^\s*@?(?:start\s+""[^""]*""\s+)?(?:""(?<exe>[^""]+)""|(?<exe>[^\s""&|<>]+))\s+(?<args>.*)$", RegexOptions.IgnoreCase);
                    if (!command.Success) continue;
                    var exe = command.Groups["exe"].Value;
                    if (exe.StartsWith("%~dp0", StringComparison.OrdinalIgnoreCase)) exe = exe.Substring(5);
                    exe = Path.GetFileName(exe);
                    if (!Regex.IsMatch(exe, @"^ACUnreal(?:[-.][A-Za-z0-9._-]+)?\.exe$", RegexOptions.IgnoreCase)) continue;
                    var target = LauncherUserDir(installation, command.Groups["args"].Value);
                    if (target == null) continue;
                    yield return new ClientTarget { Label = Path.GetFileNameWithoutExtension(file) + " (launcher)",
                        ClientPluginsDir = Path.Combine(target, "Saved", "ClientPlugins"), Detected = true };
                }
            }
        }

        private static string LauncherUserDir(string installation, string args)
        {
            string path = null;
            foreach (Match match in Regex.Matches(args, @"(?:[^\s""]+|""[^""]*"")+"))
            {
                var token = match.Value.Replace("\"", "");
                if (!token.StartsWith("-UserDir=", StringComparison.OrdinalIgnoreCase)) continue;
                if (path != null) return null;
                path = token.Substring(9);
            }
            if (string.IsNullOrWhiteSpace(path)) return null;
            if (path.StartsWith("%~dp0", StringComparison.OrdinalIgnoreCase)) path = Path.Combine(installation, path.Substring(5));
            // Do not execute batch scripts or infer where runtime substitutions point.
            if (path.IndexOfAny(new[] { '%', '^', '&', '|', '<', '>', '*', '?' }) >= 0 || Regex.IsMatch(path, @"![^!]+!")) return null;
            if (!Regex.IsMatch(path, @"^[A-Za-z]:[\\/]")) return null;
            return Directory.Exists(path) ? Path.GetFullPath(path) : null;
        }

        private static string ReadInstallLocation()
        {
            try
            {
                using (var key = Registry.CurrentUser.OpenSubKey(InstallerKey))
                    return key?.GetValue("InstallLocation") as string;
            }
            catch { return null; }
        }

        public static bool SamePath(string a, string b) =>
            string.Equals(Path.GetFullPath(a).TrimEnd('\\'), Path.GetFullPath(b).TrimEnd('\\'), StringComparison.OrdinalIgnoreCase);
    }
}
