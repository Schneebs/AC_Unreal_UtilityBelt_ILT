using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Security.Cryptography;
using System.Text;

namespace UBManager
{
    internal static class QuestTrackerImporter
    {
        private static string Key(string text)
        {
            using(var md5=MD5.Create())
                return BitConverter.ToString(md5.ComputeHash(Encoding.UTF8.GetBytes(text))).Replace("-","").ToLowerInvariant();
        }

        private static double Number(Dictionary<string,object> row,string key)
        {
            double result;
            return double.TryParse(Json.Get(row,key),NumberStyles.Float,CultureInfo.InvariantCulture,out result)
                && !double.IsInfinity(result) && !double.IsNaN(result) ? result : 0;
        }

        internal static void Import(string source,string destination,IDictionary<string,List<string>> memberships,
            ICollection<string> selected,ICollection<string> notes)
        {
            if(!Directory.Exists(source)||PluginInstaller.IsLink(source))return;
            int saved=0,unmapped=0,invalid=0;
            foreach(var accountDir in Directory.GetDirectories(source))
            {
                if(PluginInstaller.IsLink(accountDir))continue;
                string account=Path.GetFileName(accountDir);
                foreach(var file in Directory.GetFiles(accountDir,"*.quests.json"))
                {
                    if(PluginInstaller.IsLink(file))continue;
                    var filename=Path.GetFileName(file);
                    var name=filename.Substring(0,filename.Length-".quests.json".Length);
                    if(!memberships.TryGetValue(name,out var known)||known.Count!=1){++unmapped;continue;}
                    var world=known[0];
                    if(selected!=null&&!selected.Contains(world,StringComparer.OrdinalIgnoreCase))continue;
                    var target=Path.Combine(destination,Key(world),Key(account),Key(name)+".json");
                    var time=File.GetLastWriteTimeUtc(file);
                    if(File.Exists(target)&&File.GetLastWriteTimeUtc(target)>=time)continue;
                    string tmp=null;
                    try
                    {
                        if(new FileInfo(file).Length>8*1024*1024)throw new InvalidDataException();
                        var entries=Json.Parse(File.ReadAllText(file)) as object[];
                        if(entries==null)throw new InvalidDataException();
                        var rows=new Dictionary<string,object>(StringComparer.Ordinal);
                        foreach(var entry in entries)
                        {
                            var row=entry as Dictionary<string,object>;
                            if(row==null)continue;
                            var key=Json.Get(row,"key");
                            if(string.IsNullOrWhiteSpace(key)||key=="null")continue;
                            // Retail serializes numeric fields as strings except canBeCompletedOn.
                            // Its maxSolves capture loses the sign, so preserve timer presence independently.
                            var converted=new Dictionary<string,object>{{"solves",Number(row,"solves")},{"max",Number(row,"maxSolves")},
                                {"completed",Number(row,"completedOn")},{"repeat",Number(row,"repeatTime")},{"description",Json.Get(row,"description")??""}};
                            if(row.TryGetValue("canBeCompletedOn",out var timer)&&(timer is int||timer is long||timer is decimal||timer is double))
                                converted["script_ready_at"]=Number(row,"canBeCompletedOn");
                            rows[key]=converted;
                        }
                        Directory.CreateDirectory(Path.GetDirectoryName(target));
                        tmp=target+"."+Guid.NewGuid().ToString("N")+".tmp";
                        File.WriteAllText(tmp,Json.Stringify(new Dictionary<string,object>{{"world",world},{"account",account},{"character",name},{"rows",rows}}),new UTF8Encoding(false));
                        File.SetLastWriteTimeUtc(tmp,time);
                        if(File.Exists(target))
                        {
                            if(File.GetLastWriteTimeUtc(target)>=time)continue;
                            File.Replace(tmp,target,null);
                        }
                        else File.Move(tmp,target);
                        ++saved;
                    }
                    catch(Exception ex) when(ex is InvalidDataException||ex is IOException||ex is UnauthorizedAccessException||ex is ArgumentException||ex is InvalidOperationException||ex is FormatException){++invalid;}
                    finally{if(tmp!=null&&File.Exists(tmp))File.Delete(tmp);}
                }
            }
            notes.Add("QuestTracker imported "+saved+" snapshots. Skipped "+unmapped+" missing or ambiguous server mappings and "+invalid+" unreadable snapshots.");
        }
    }
}
