using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;

namespace UBManager
{
    internal static class GearBaselineImporter
    {
        /// <summary>
        /// The plugin's profile file name for a server and character: settings.profile_file_key in the Lua plugin
        /// (first 48 bytes with anything but letters, digits, '-' and '_' replaced by '_', then '-' and the FNV-1a
        /// 32-bit hash of the whole UTF-8 name). Both sides must agree or the plugin never finds the file.
        /// </summary>
        internal static string ProfileKey(string server,string character)
        {
            var bytes=Encoding.UTF8.GetBytes(server+"-"+character);
            var key=new StringBuilder();uint hash=2166136261;
            for(int i=0;i<bytes.Length;i++)
            {
                byte c=bytes[i];
                hash=unchecked((hash^c)*16777619);
                bool valid=c>=48&&c<=57||c>=65&&c<=90||c>=97&&c<=122||c==45||c==95;
                if(i<48)key.Append(valid?(char)c:'_');
            }
            return key+"-"+hash.ToString("x8",CultureInfo.InvariantCulture);
        }
        /// <summary>
        /// Copies baselines and upgrade history the client used to keep in Profiles\utilitybelt\GearBaselines\World\Character
        /// into the plugin's own groups (Library\gear_baseline, Library\gear_history). A file already in the library wins;
        /// originals are left in place.
        /// </summary>
        internal static void MigrateNative(string library,List<string> notes)
        {
            var root=Path.Combine(Path.GetDirectoryName(Path.GetFullPath(library).TrimEnd(Path.DirectorySeparatorChar)),"GearBaselines");
            if(!Directory.Exists(root)) return;
            var files=new[]{new[]{"gear-baseline.json","gear_baseline",""},new[]{"gear-baseline.json.bak","gear_baseline","-bak"},
                new[]{"gear-upgrade-history.json","gear_history",""}};
            foreach(var worldDir in Subdirectories(root,notes))
            foreach(var charDir in Subdirectories(worldDir,notes))
            {
                var key=ProfileKey(Path.GetFileName(worldDir),Path.GetFileName(charDir));
                foreach(var f in files)
                {
                    var source=Path.Combine(charDir,f[0]);
                    var target=Path.Combine(library,f[1],key+f[2]+".json");
                    try
                    {
                        if(!File.Exists(source)||File.Exists(target)) continue;
                        if(new FileInfo(source).Length>8*1024*1024) throw new InvalidDataException("exceeds 8 MiB");
                        // copy only what the plugin will read, so a rejected native file never hides a valid r_gear one
                        var doc=Json.ReadObjectFile(source);
                        if(f[1]=="gear_baseline" ? !PluginReadsBaseline(doc,Path.GetFileName(worldDir),Path.GetFileName(charDir)) : !PluginReadsHistory(doc))
                            throw new InvalidDataException("not in the form the plugin reads; original left in place");
                        Directory.CreateDirectory(Path.GetDirectoryName(target));
                        File.Copy(source,target);
                    }
                    catch(Exception e) when(e is IOException || e is UnauthorizedAccessException || e is ArgumentException ||
                        e is InvalidOperationException || e is InvalidDataException || e is FormatException)
                    {notes.Add("Skipped "+source+": "+e.Message);}
                }
            }
        }
        // The Lua plugin's checks (79_gearbaseline.lua valid, 79_zgear_store.lua store.valid), in outline.
        private static bool PluginReadsBaseline(Dictionary<string,object> doc,string server,string character)
        {
            if(Number(doc,"schema")!=1 || Number(doc,"revision")<1 || Json.Get(doc,"server")!=server || Json.Get(doc,"character")!=character) return false;
            if(!(doc.TryGetValue("pieces",out var data) && data is object[] pieces) || pieces.Length==0 || pieces.Length>64) return false;
            var ids=new HashSet<long>();
            foreach(var value in pieces)
            {
                if(!(value is Dictionary<string,object> piece) || !(piece.TryGetValue("name",out var name) && name is string)) return false;
                long id=Number(piece,"id"),cls=Number(piece,"object_class"),slot=Number(piece,"equipped_slot");
                if(id<1 || id>uint.MaxValue || !ids.Add(id) || cls<2 || cls>4 || slot<=0) return false;
            }
            return true;
        }
        private static bool PluginReadsHistory(Dictionary<string,object> doc)
        {
            if(!(doc.TryGetValue("rows",out var rows) && rows is object[] list && list.Length<=100 && doc.TryGetValue("tokens",out var tokens) && tokens is object[] tokenList)) return false;
            if(doc.ContainsKey("schema") && Number(doc,"schema")!=1) return false;
            foreach(var t in tokenList) if(!(t is string)) return false;
            foreach(var value in list)
            {
                if(!(value is Dictionary<string,object> row)) return false;
                if(row.TryGetValue("token",out var token) && token!=null && !(token is string)) return false;
                if(row.TryGetValue("lines",out var lines) && lines!=null)
                {
                    if(!(lines is object[] parts)) return false;
                    foreach(var part in parts) if(!(part is object[] texts) || texts.Any(x=>!(x is string))) return false;
                }
            }
            return true;
        }
        // A folder that cannot be listed is noted and skipped, so the retail import still runs.
        private static string[] Subdirectories(string dir,List<string> notes)
        {
            try { return Directory.GetDirectories(dir); }
            catch(Exception e) when(e is IOException || e is UnauthorizedAccessException || e is ArgumentException)
            { notes.Add("Skipped "+dir+": "+e.Message); return new string[0]; }
        }
        private static long Number(Dictionary<string,object> row,string key,long fallback=0) =>
            row.TryGetValue(key,out var value) && long.TryParse(Convert.ToString(value,CultureInfo.InvariantCulture),out var n) ? n : fallback;
        internal static void Import(string library,string dir,string world,string character,List<string> notes)
        {
            var path=Path.Combine(dir,"gear-baseline.json");
            if(!File.Exists(path)) return;
            try
            {
                if(new FileInfo(path).Length>8*1024*1024) throw new InvalidDataException("exceeds 8 MiB");
                var doc=Json.ReadObjectFile(path);
                if(Number(doc,"Schema")!=1 || !String.Equals(Json.Get(doc,"World"),world,StringComparison.OrdinalIgnoreCase) ||
                    !String.Equals(Json.Get(doc,"Character"),character,StringComparison.OrdinalIgnoreCase))
                    throw new InvalidDataException("schema or character identity mismatch");
                if(!(doc.TryGetValue("Pieces",out var data) && data is object[] raw) ||raw.Length==0||raw.Length>64)
                    throw new InvalidDataException("invalid worn piece list");
                var rows=new List<object>();var ids=new HashSet<uint>();
                foreach(var value in raw)
                {
                    if(!(value is Dictionary<string,object> piece))throw new InvalidDataException("invalid piece");
                    long guid=Number(piece,"ObjectId"),cls=Number(piece,"ObjectClass"),slot=Number(piece,"EquippedSlots");
                    if(guid<int.MinValue||guid>uint.MaxValue||guid==0||!ids.Add(unchecked((uint)guid))||cls<2||cls>4||slot<=0||String.IsNullOrEmpty(Json.Get(piece,"Name")))
                        throw new InvalidDataException("invalid or duplicate worn piece");
                    var ints=new Dictionary<string,object>(Json.GetObject(piece,"RawInts") ?? new Dictionary<string,object>());
                    if(!ints.ContainsKey("50109"))ints["50109"]=Number(piece,"Tier");
                    if(!ints.ContainsKey("218103821"))ints["218103821"]=Number(piece,"Coverage");
                    if(!ints.ContainsKey("218103822"))ints["218103822"]=Number(piece,"EquipableSlots");
                    var row=new Dictionary<string,object>{
                        ["id"]=unchecked((uint)guid),["name"]=Json.Get(piece,"Name"),["object_class"]=cls,["equipped_slot"]=slot,
                        ["identified"]=Number(piece,"Format")!=0,["int_properties"]=ints,["use"]=Json.Get(piece,"RawUse")??"",
                        ["description"]=Json.Get(piece,"RawDescription")??"",["spell_ids"]=piece.TryGetValue("Spells",out var spells)?spells:new object[0],
                        ["retail"]=piece
                    };
                    rows.Add(row);
                }
                var result=new Dictionary<string,object>{
                    ["schema"]=1,["source"]="retail",["server"]=world,["character"]=character,["revision"]=Math.Max(1,Number(doc,"Revision")),
                    ["saved_at"]=Json.Get(doc,"SavedAtUtc")??"",["pieces"]=rows,["policy_version"]=Number(doc,"PolicyVersion"),
                    ["capture_notes"]=doc.TryGetValue("CaptureNotes",out var captureNotes)?captureNotes:new object[0]
                };
                // world and character come from scanned directory names, never from the imported document. The plugin
                // reads it as profiles group r_gear, file ProfileKey(world, character).
                Json.WriteFile(Path.Combine(library,"r_gear",ProfileKey(world,character)+".json"),result);
            }
            catch(Exception e) when(e is IOException || e is UnauthorizedAccessException || e is ArgumentException ||
                e is InvalidOperationException || e is InvalidDataException || e is FormatException)
            {notes.Add("Skipped "+path+": "+e.Message);}
        }
    }
}
