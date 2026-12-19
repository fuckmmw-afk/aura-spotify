#!/usr/bin/env python3
"""Pulls the Metal source strings out of Objective-C files (static NSString *const kShader = @"..." with \\n\\ line
ends) into .metal files, so CI can compile them offline: the phone compiles them only at run time."""
import re, sys
from pathlib import Path

out = Path(sys.argv[1]); out.mkdir(parents=True, exist_ok=True)
for src in sys.argv[2:]:
    text = Path(src).read_text()
    m = re.search(r'kShader = @"\\\n(.*?)";\n', text, re.S)
    if not m:
        sys.exit(f"{src}: no kShader")
    body = m.group(1).replace("\\n\\\n", "\n").replace('\\"', '"').replace("\\'", "'").replace("\\\\", "\\").replace("\\n", "\n")
    (out / (Path(src).stem + ".metal")).write_text(body)
    print("extracted", src)
