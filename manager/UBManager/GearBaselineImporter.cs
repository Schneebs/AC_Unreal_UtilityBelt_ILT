using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;

namespace UBManager
{
    internal static class GearBaselineImporter
    {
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
                // world and character come from scanned directory names, never from the imported document.
                Json.WriteFile(Path.Combine(library,"r_gear","worlds",world,"characters",character,"gear-baseline.json"),result);
            }
            catch(Exception e) when(e is IOException || e is UnauthorizedAccessException || e is ArgumentException ||
                e is InvalidOperationException || e is InvalidDataException || e is FormatException)
            {notes.Add("Skipped "+path+": "+e.Message);}
        }
    }
}
