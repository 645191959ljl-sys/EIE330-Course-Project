"""Prepare a temporary input for the course's Verilator 4.038."""
from pathlib import Path
import re
import sys

source, output = (Path(path) for path in sys.argv[1:])
text = source.read_text()
# Inline the map data so the course launcher can compile the copy from any cwd.
def include_file(match):
    return (source.parent / match.group(1)).read_text()

text = re.sub(r'`include\s+"([^"]+)"', include_file, text)
# Expand inner loops first. Reset loops need no expansion.
patterns = [
    ("turn", 4, r"begin\s+try_dir"),
    ("slot", 6, r"begin\s+box_active"),
    ("slot", 4, r"begin\s+\{monster_x"),
    ("slot", 4, r"if\s*\(monster_hp\[slot\]\s*>\s*0\s*\)"),
    ("slot", 4, r"if\s*\(monster_hp\[slot\]\s*>\s*0\s*&&"),
]
for variable, count, body_start in patterns:
    loop = rf"for\s*\(\s*{variable}\s*=\s*0\s*;\s*{variable}\s*<\s*{count}\s*;[^)]*\)"
    match = re.search(loop + rf"(?=\s*{body_start})", text)
    if not match:
        raise ValueError(f"Missing expected loop for {variable}: {body_start}")
    start, head_end = match.span()
    first_begin = text.index('begin', head_end)
    depth = 0
    end = None
    for match in re.finditer(r'\bbegin\b|\bend\b', text[first_begin:]):
        depth += 1 if match.group() == 'begin' else -1
        if depth == 0:
            end = first_begin + match.end()
            break
    if end is None:
        raise RuntimeError('unbalanced begin/end')
    body = text[head_end:end]
    # The four monster slots fit in two bits. Replace the slice before the
    # index so slot[1:0] becomes a two-bit literal, never an invalid 0[1:0].
    def expand_index(i):
        part = body.replace("slot[1:0]", f"2'd{i}") if variable == "slot" else body
        return re.sub(r'\b' + variable + r'\b', str(i), part)

    replacement = '\n'.join(
        '// Static bank index ' + str(i) + '\n' + expand_index(i)
        for i in range(count)
    )
    text = text[:start] + replacement + text[end:]
output.write_text(text, encoding="ascii")
print('Expanded fixed banks for Verilator 4.038')
