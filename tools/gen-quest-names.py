"""Generate the compact Lua quest-name catalog from retail UtilityBelt's quests.xml."""
from collections import Counter
import itertools
import os
from pathlib import Path
import sys
import xml.etree.ElementTree as ET

names = {}
for entry in ET.parse(sys.argv[1]).getroot():
    if entry.text:
        names.setdefault(entry.tag.lower(), entry.text)
blocks = {}
counts = Counter()
for prefix, entries in itertools.groupby(sorted(names.items()), key=lambda item: item[0][:2]):
    block = []
    previous_key = previous_name = ""
    for key, name in entries:
        # Count bytes because Lua indexes UTF-8 strings by byte.
        k = len(os.path.commonprefix([previous_key.encode(), key.encode()]))
        n = len(os.path.commonprefix([previous_name.encode(), name.encode()]))
        k, n = min(k, 90), min(n, 90)
        key_tail = key.encode()[k:].decode()
        name_tail = name.encode()[n:].decode()
        assert max(k, n) <= 90 and not any(c in key + name for c in "\t\n\r")
        block.append((chr(33+k) + chr(33+n), key_tail, name_tail))
        counts.update((key_tail, name_tail))
        previous_key, previous_name = key, name
    blocks[prefix] = block

# Share repeated suffixes between unrelated two-letter blocks. Reserve tokens
# outside the set of literal suffixes so the decoder needs one table lookup.
rows = ["-- Generated from retail quests.xml by tools/gen-quest-names.py.", "local quest_name_blocks = {", "    suffixes = {"]
tokens = {}
for suffix, count in counts.most_common():
    token = "~" + str(len(tokens))
    if token in counts or "]=]" in suffix or suffix.endswith("]=") or suffix.startswith("["):
        continue
    definition = f'    ["{token}"] = [=[{suffix}]=],'
    if count * (len(suffix.encode()) - len(token)) > len(definition.encode()) + 1:
        tokens[suffix] = token
        rows.append(definition)
rows.append("    },")
for prefix, block in blocks.items():
    encoded = "\n".join(header + tokens.get(key, key) + "\t" + tokens.get(name, name)
                        for header, key, name in block)
    assert "]=]" not in encoded and prefix.isalnum()
    rows.append(f'    ["{prefix}"] = [=[{encoded}]=],')
rows.append("}")
target = Path(__file__).resolve().parents[1] / "plugin/src/64_quest_names.lua"
target.write_bytes(("\n".join(rows) + "\n").encode())
