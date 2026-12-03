#!/usr/bin/env python3
"""Integrate visible automatic PS1 covers and connect the animated case to details."""
from pathlib import Path
import re
import sys

project = Path(sys.argv[1])
cover = project / "lib/widgets/game_cover.dart"
if not cover.is_file():
    raise SystemExit("ERROR: game_cover.dart not found")
src = cover.read_text(encoding="utf-8")
if "class GameCover" not in src or "GlassCasePainter" not in src:
    raise SystemExit("ERROR: original animated/glass cover implementation missing")

# Ensure GameCover receives the game title.
ctor = re.search(r"const\\s+GameCover\\s*\\(\\s*\\{([^}]*)\\}\\s*\\)\\s*;", src)
if not ctor:
    raise SystemExit("ERROR: GameCover constructor not recognized")
if "this.title" not in ctor.group(1):
    args = ctor.group(1)
    src = src[:ctor.start(1)] + args.rstrip().rstrip(",") + ", this.title" + src[ctor.end(1):]
if not re.search(r"final\\s+String\\?\\s+title\\s*;", src):
    field = re.search(r"final\\s+String\\s+format\\s*;", src)
    if not field:
        raise SystemExit("ERROR: GameCover format field not found")
    src = src[:field.end()] + "\\n  final String? title;" + src[field.end():]

# Add the network cover as the LAST Stack child so it is not hidden behind
# the existing case/background layers.
if "libretro-thumbnails/Sony_-_PlayStation" not in src:
    stack = re.search(r"Stack\\s*\\([\\s\\S]*?children\\s*:\\s*\\[", src)
    if not stack:
        raise SystemExit("ERROR: GameCover Stack children not found")
    start = stack.end() - 1
    depth, quote, escaped = 0, None, False
    end = None
    for i in range(start, len(src)):
        ch = src[i]
        if quote:
            if escaped:
                escaped = False
            elif ch == "\\\\":
                escaped = True
            elif ch == quote:
                quote = None
            continue
        if ch in ("'", '"'):
            quote = ch
        elif ch == "[":
            depth += 1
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

# Pass titles to every cover in the library/details UI.
updated = 0
for rel in ("lib/widgets/game_card.dart", "lib/screens/game_details_screen.dart"):
    path = project / rel
    if not path.is_file():
        raise SystemExit("ERROR: expected source file missing: " + rel)
    content = path.read_text(encoding="utf-8")
    content, count = re.subn(
        r"GameCover\\(\\s*format:\\s*game\\.format\\s*\\)",
        "GameCover(format: game.format, title: game.title)",
        content,
    )
    if rel.endswith("game_card.dart") and count == 0 and "title: game.title" not in content:
        raise SystemExit("ERROR: GameCover call not found in game_card.dart")
    if count:
        path.write_text(content, encoding="utf-8")
        updated += count

# The animation widget was being compiled but never mounted by any screen.
details = project / "lib/screens/game_details_screen.dart"
content = details.read_text(encoding="utf-8")
if "animated_game_case.dart" not in content:
    content = content.replace(
        "import '../widgets/game_cover.dart';",
        "import '../widgets/game_cover.dart';\\nimport '../widgets/animated_game_case.dart';",
    )
# Replace only the visual widget in the game details page. Library cards retain covers.
content, animation_uses = re.subn(
    r"GameCover\\(format:\\s*game\\.format,\\s*title:\\s*game\\.title\\)",
    "AnimatedGameCase(title: game.title)",
    content,
)
if animation_uses == 0 and "AnimatedGameCase(title: game.title)" not in content:
    raise SystemExit("ERROR: could not connect AnimatedGameCase to game details screen")
details.write_text(content, encoding="utf-8")

final_cover = cover.read_text(encoding="utf-8")
final_details = details.read_text(encoding="utf-8")
if "GlassCasePainter" not in final_cover or "libretro-thumbnails/Sony_-_PlayStation" not in final_cover:
    raise SystemExit("ERROR: automatic cover/glass case validation failed")
if "AnimatedGameCase(title: game.title)" not in final_details:
    raise SystemExit("ERROR: animated case is not mounted in game details")
print(f"Automatic covers layered above the case; {updated} library cover call(s) updated; animated case mounted ({animation_uses} replacement(s)).")
