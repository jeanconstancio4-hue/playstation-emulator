#!/usr/bin/env python3
"""Integrates automatic covers while leaving the animated case implementation intact."""
from pathlib import Path
import re
import sys

project = Path(sys.argv[1])
cover = project / "lib/widgets/game_cover.dart"
if not cover.is_file():
    raise SystemExit("ERROR: animated game_cover.dart was not found.")
src = cover.read_text(encoding="utf-8")
if "class GameCover" not in src or "GlassCasePainter" not in src:
    raise SystemExit("ERROR: original GlassCasePainter integration is missing; no change applied.")

ctor = re.search(r"const\\s+GameCover\\s*\\(\\s*\\{([^}]*)\\}\\s*\\)\\s*;", src)
if not ctor:
    raise SystemExit("ERROR: GameCover constructor not recognized; no change applied.")
args = ctor.group(1)
if "this.title" not in args:
    new_args = args.rstrip().rstrip(",") + ", this.title"
    src = src[:ctor.start(1)] + new_args + src[ctor.end(1):]
if not re.search(r"final\\s+String\\?\\s+title\\s*;", src):
    field = re.search(r"final\\s+String\\s+format\\s*;", src)
    if not field:
        raise SystemExit("ERROR: format field not found; no change applied.")
    src = src[:field.end()] + "\\n  final String? title;" + src[field.end():]

if "libretro-thumbnails/Sony_-_PlayStation" not in src:
    stack = re.search(r"Stack\\s*\\([\\s\\S]*?children\\s*:\\s*\\[", src)
    if not stack:
        raise SystemExit("ERROR: Stack layers for the animated cover were not found; no change applied.")
    insert_at = stack.end()
    image_layer = """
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
    src = src[:insert_at] + image_layer + src[insert_at:]
cover.write_text(src, encoding="utf-8")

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
    if rel.endswith("game_card.dart") and count == 0:
        raise SystemExit("ERROR: GameCover call not found in " + rel)
    if count:
        path.write_text(content, encoding="utf-8")
        updated += count

check = cover.read_text(encoding="utf-8")
if "GlassCasePainter" not in check or "libretro-thumbnails/Sony_-_PlayStation" not in check:
    raise SystemExit("ERROR: final animated-cover validation failed.")
print(f"Automatic covers integrated; {updated} GameCover call(s) updated; original GlassCasePainter retained.")
