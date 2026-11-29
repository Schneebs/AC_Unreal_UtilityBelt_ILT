using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Security.Cryptography;

namespace UBManager
{
    // The character-equipment folder is shared with /ub equip create. A sidecar
    // records only manager-written bytes. Legacy or locally edited files stay
    // under the player's control even when retail has a file of the same name.
    internal sealed class EquipmentImport
    {
        private const string Stamp = ".ub-import.sha256";
        private readonly HashSet<string> active = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        private static string Hash(string path)
        {
            using (var stream=File.OpenRead(path))
            using (var sha=SHA256.Create()) return BitConverter.ToString(sha.ComputeHash(stream)).Replace("-","");
        }

        internal bool Copy(string source,string dest)
        {
            active.Add(dest);
            string stamp=dest+Stamp;
            bool exists=File.Exists(dest);
            if(exists && (!File.Exists(stamp) || File.ReadAllText(stamp)!=Hash(dest))) return false;
            string temp=Path.Combine(Path.GetDirectoryName(dest),Guid.NewGuid().ToString("N")+".tmp");
            try
            {
                File.Copy(source,temp);
                string digest=Hash(temp);
                if(exists) File.Replace(temp,dest,null); else File.Move(temp,dest);
                File.WriteAllText(stamp,digest);
            }
            finally { if(File.Exists(temp))File.Delete(temp); }
            return true;
        }

        internal void Prune(string dir)
        {
            if(!Directory.Exists(dir) || PluginInstaller.IsLink(dir))return;
            foreach(var stamp in Directory.GetFiles(dir,"*.utl"+Stamp))
            {
                if((File.GetAttributes(stamp)&FileAttributes.ReparsePoint)!=0)continue;
                var dest=stamp.Substring(0,stamp.Length-Stamp.Length);
                if(active.Contains(dest))continue;
                if(File.Exists(dest) && (File.GetAttributes(dest)&FileAttributes.ReparsePoint)==0 && File.ReadAllText(stamp)==Hash(dest))
                    File.Delete(dest);
                File.Delete(stamp);
            }
            foreach(var child in Directory.GetDirectories(dir))Prune(child);
        }
    }
}
