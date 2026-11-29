using System;
using System.IO;
using System.Text;
using System.Linq;
using System.Collections.Generic;
using LiteDB;

namespace UBManager
{
    internal static class LandblockImporter
    {
        private static uint Id(BsonValue value)
        {
            if (!value.IsNumber || value.AsInt64<int.MinValue || value.AsInt64>uint.MaxValue) throw new InvalidDataException("Invalid object id.");
            return unchecked((uint)value.AsInt64);
        }

        private static long Checked(BsonDocument row) => row["LastCheck"].IsDateTime
            ? new DateTimeOffset(row["LastCheck"].AsDateTime.ToUniversalTime()).ToUnixTimeSeconds() : 0;

        private static Dictionary<string,object> Vector(BsonValue v, bool rotation)
        {
            if (!v.IsDocument) throw new InvalidDataException("Missing spawn frame.");
            var result=new Dictionary<string,object>();
            foreach (var key in rotation?new[]{"X","Y","Z","W"}:new[]{"X","Y","Z"})
            {
                var n=v.AsDocument[key];
                if (!n.IsNumber || double.IsInfinity(n.AsDouble) || double.IsNaN(n.AsDouble)) throw new InvalidDataException("Invalid coordinate.");
                result[key.ToLowerInvariant()]=n.AsDouble;
            }
            return result;
        }

        private static Dictionary<string,object> Template(BsonDocument t,uint id)
        {
            var result=new Dictionary<string,object>{{"wcid",id},{"weenieType",t["Type"].AsInt32},{"checked_at",Checked(t)}};
            foreach (var name in new[]{"IntStats","StringStats","DIDStats","FloatStats","BoolStats"})
            {
                var rows=new List<object>();
                if (t[name].IsDocument)
                    foreach(var pair in t[name].AsDocument)
                        if (int.TryParse(pair.Key,out var key)) rows.Add(
                            new Dictionary<string,object>{{"key",key},{"value",pair.Value.RawValue}});
                result[name=="DIDStats"?"didStats":char.ToLowerInvariant(name[0])+name.Substring(1)]=rows;
            }
            return result;
        }

        internal static void Import(LiteDatabase db,string dir,List<string> notes)
        {
            int valid=0, failed=0, invalid=0;
            var weenies=db.GetCollection("weenies");
            foreach(var row in db.GetCollection("landblocks").FindAll())
            {
                if(row["CheckFailCount"].IsNumber&&row["CheckFailCount"].AsInt32>0){++failed;continue;}
                string tmp=null;
                try
                {
                    uint block=Id(row["_id"])&0xffff0000u;
                    long checkedAt=Checked(row);
                    if (!row["Weenies"].IsArray||!row["Links"].IsArray||checkedAt<=0)throw new InvalidDataException();
                    var path=Path.Combine(dir,block.ToString("X8")+".json");
                    if(Directory.Exists(dir)&&PluginInstaller.IsLink(dir))throw new IOException("LSD cache folder is a link.");
                    if(File.Exists(path)&&(PluginInstaller.IsLink(path)||long.TryParse(Json.Get(Json.ReadObjectFile(path),"checked_at"),out var existing)&&existing>=checkedAt))continue;
                    var spawns=new List<object>();var links=new List<object>();var templates=new Dictionary<string,object>();
                    var ids=new HashSet<uint>();var wcids=new HashSet<uint>();
                    foreach(var v in row["Weenies"].AsArray)
                    {
                        var s=v.AsDocument;uint id=Id(s.ContainsKey("_id")?s["_id"]:s["Id"]),wcid=Id(s["Wcid"]);
                        var pos=s["Position"].AsDocument;uint cell=Id(pos["Landcell"]);
                        if(wcid==0||(cell&0xffff0000u)!=block||!ids.Add(id))throw new InvalidDataException();
                        var frame=pos["Frame"].AsDocument;
                        spawns.Add(new Dictionary<string,object>{{"id",id},{"wcid",wcid},{"pos",new Dictionary<string,object>{{"objcell_id",cell},
                            {"frame",new Dictionary<string,object>{{"origin",Vector(frame["Origin"],false)},{"angles",Vector(frame["Angles"],true)}}}}}});
                        if(wcids.Add(wcid))
                        {
                            var t=weenies.FindById(unchecked((int)wcid));
                            if(t!=null&&t["Type"].IsNumber&&(!t["CheckFailCount"].IsNumber||t["CheckFailCount"].AsInt32==0))
                                templates[wcid.ToString()]=Template(t,wcid);
                        }
                    }
                    foreach(var v in row["Links"].AsArray)
                    {
                        var l=v.AsDocument;var link=new Dictionary<string,object>{{"source",Id(l["Source"])},{"target",Id(l["Target"])}};
                        if(l["Description"].IsString)link["desc"]=l["Description"].AsString;
                        links.Add(link);
                    }
                    var data=new Dictionary<string,object>{{"checked_at",checkedAt},{"templates",templates},{"templates_complete",wcids.Count==templates.Count},
                        {"value",new Dictionary<string,object>{{"weenies",spawns},{"links",links}}}};
                    Directory.CreateDirectory(dir);tmp=path+"."+Guid.NewGuid().ToString("N")+".tmp";
                    File.WriteAllText(tmp,Json.Stringify(data),new UTF8Encoding(false));
                    if(File.Exists(path))File.Replace(tmp,path,null);else File.Move(tmp,path);
                    ++valid;
                }
                catch(Exception e) when(e is InvalidDataException||e is InvalidCastException||e is NullReferenceException||e is OverflowException
                    ||e is IOException||e is UnauthorizedAccessException||e is ArgumentException||e is InvalidOperationException){++invalid;}
                finally{if(tmp!=null&&File.Exists(tmp))File.Delete(tmp);}
            }
            notes.Add($"Lifestoned cache: imported {valid} landblocks, skipped {failed} failed and {invalid} unreadable entries.");
        }
    }
}
