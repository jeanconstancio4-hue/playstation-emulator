#!/usr/bin/env python3
"""Integrate automatic covers and mount the animated case on the details screen."""
from pathlib import Path
import re
import sys

project = Path(sys.argv[1])
cover = project / "lib/widgets/game_cover.dart"
details = project / "lib/screens/game_details_screen.dart"

if not cover.is_file() or not details.is_file():
    raise SystemExit("ERROR: expected game cover/details source files are missing")

src = cover.read_text(encoding="utf-8")
if "class GameCover" not in src or "GlassCasePainter" not in src:
    raise SystemExit("ERROR: original glass case implementation missing")

ctor = re.search(r"const\s+GameCover\s*\(\s*\{([^}]*)\}\s*\)\s*;", src)
if not ctor:
    raise SystemExit("ERROR: GameCover constructor not recognized")
if "this.title" not in ctor.group(1):
    args = ctor.group(1)
    src = src[:ctor.start(1)] + args.rstrip().rstrip(",") + ", this.title" + src[ctor.end(1):]
if not re.search(r"final\s+String\?\s+title\s*;", src):
    field = re.search(r"final\s+String\s+format\s*;", src)
    if not field:
        raise SystemExit("ERROR: GameCover format field not found")
    src = src[:field.end()] + "\n  final String? title;" + src[field.end():]

# Add cover art as the final Stack layer, above the case artwork.
if "libretro-thumbnails/Sony_-_PlayStation" not in src:
    stack = re.search(r"Stack\s*\([\s\S]*?children\s*:\s*\[", src)
    if not stack:
        raise SystemExit("ERROR: GameCover Stack children not found")
    start = stack.end() - 1
    depth, quote, escaped = 0, None, False
    end = None
    for i in range(start, len(src)):
        ch = src[i]
        if quote:
            if escaped: escaped = False
            elif ch == "\\": escaped = True
            elif ch == quote: quote = None
            continue
        if ch in ("'", '"'): quote = ch
        elif ch == "[": depth += 1
        elif ch == "]":
            depth -= 1
            if depth == 0:
                end = i
                break
    if end is None:
        raise SystemExit("ERROR: could not locate end of GameCover Stack children")
    layer = """
          if (title != null && title!.trim().isNotEmpty)
            Positioned.fill(
              child: Image.network(
                'https://raw.githubusercontent.com/libretro-thumbnails/Sony_-_PlayStation/master/Named_Boxarts/' + Uri.encodeComponent(title!.trim()) + '.png',
                fit: BoxFit.contain,
                filterQuality: FilterQuality.medium,
                errorBuilder: (_, __, ___) => const SizedBox.expand(),
              ),
            ),
"""
    src = src[:end] + layer + src[end:]
cover.write_text(src, encoding="utf-8")

# Pass game titles into cover widgets wherever the source uses GameCover.
for rel in ("lib/widgets/game_card.dart", "lib/screens/game_details_screen.dart"):
    path = project / rel
    if not path.is_file():
        continue
    content = path.read_text(encoding="utf-8")
    content = re.sub(
        r"GameCover\(\s*format:\s*game\.format\s*\)",
        "GameCover(format: game.format, title: game.title)",
        content,
    )
    path.write_text(content, encoding="utf-8")

# The detail screen from animation-integration.zip uses a different GameCover
# call shape. Mount the animation in Scaffold.body instead of relying on that
# brittle exact-text replacement.
content = details.read_text(encoding="utf-8")
if "animated_game_case.dart" not in content:
    imports = re.findall(r"^import\s+['\"][^'\"]+['\"];\s*$", content, re.M)
    if imports:
        last = imports[-1]
        content = content.replace(last, last + "\nimport '../widgets/animated_game_case.dart';", 1)
    else:
        content = "import '../widgets/animated_game_case.dart';\n" + content

if "AnimatedGameCase(" not in content:
    # Find the Scaffold body expression and wrap it without depending on its
    # concrete widget type or constructor formatting.
    scaffold = re.search(r"\bScaffold\s*\(", content)
    if not scaffold:
        raise SystemExit("ERROR: no Scaffold found in game details screen")
    body = re.search(r"\bbody\s*:\s*", content[scaffold.end():])
    if not body:
        raise SystemExit("ERROR: Scaffold.body not found in game details screen")
    value_start = scaffold.end() + body.end()

    depth = 0
    quote = None
    escaped = False
    line_comment = False
    block_comment = False
    i = value_start
    value_end = None
    while i < len(content):
        ch = content[i]
        nxt = content[i+1] if i+1 < len(content) else ""
        if line_comment:
            if ch == "\n": line_comment = False
            i += 1; continue
        if block_comment:
            if ch == "*" and nxt == "/": block_comment = False; i += 2; continue
            i += 1; continue
        if quote:
            if escaped: escaped = False
            elif ch == "\\": escaped = True
            elif ch == quote: quote = None
            i += 1; continue
        if ch == "/" and nxt == "/": line_comment = True; i += 2; continue
        if ch == "/" and nxt == "*": block_comment = True; i += 2; continue
        if ch in ("'", '"'): quote = ch
        elif ch in "([{": depth += 1
        elif ch in ")]}":
            if depth == 0: break
            depth -= 1
        elif ch == "," and depth == 0:
            value_end = i
            break
        i += 1
    if value_end is None:
        raise SystemExit("ERROR: could not safely locate end of Scaffold.body expression")

    original_body = content[value_start:value_end].strip()
    wrapped = (
        "Stack(\n"
        "          children: [\n"
        f"            {original_body},\n"
        "            const Positioned(\n"
        "              left: 0, right: 0, bottom: 0,\n"
        "              child: IgnorePointer(\n"
        "                child: SizedBox(\n"
        "                  height: 190,\n"
        "                  child: AnimatedGameCase(title: 'PlayStation'),\n"
        "                ),\n"
        "              ),\n"
        "            ),\n"
        "          ],\n"
        "        )"
    )
    content = content[:value_start] + wrapped + content[value_end:]

if "AnimatedGameCase(" not in content:
    raise SystemExit("ERROR: animation widget was not mounted in Scaffold.body")
details.write_text(content, encoding="utf-8")

final_cover = cover.read_text(encoding="utf-8")
final_details = details.read_text(encoding="utf-8")
if "GlassCasePainter" not in final_cover or "libretro-thumbnails/Sony_-_PlayStation" not in final_cover:
    raise SystemExit("ERROR: automatic cover/glass case validation failed")
if "AnimatedGameCase(" not in final_details or "animated_game_case.dart" not in final_details:
    raise SystemExit("ERROR: animated case import/mount validation failed")
print("Automatic covers integrated; AnimatedGameCase mounted in Scaffold.body.")
