import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'disc_icon.dart';

/// Busca automaticamente a arte da caixa no catálogo Libretro.
class GameCover extends StatelessWidget {
  const GameCover({super.key, required this.format, this.title});

  final String format;
  final String? title;

  String? get _coverUrl {
    final name = title?.trim();
    if (name == null || name.isEmpty) return null;
    return 'https://raw.githubusercontent.com/libretro-thumbnails/Sony_-_PlayStation/master/Named_Boxarts/${Uri.encodeComponent(name)}.png';
  }

  @override
  Widget build(BuildContext context) {
    final url = _coverUrl;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: Colors.transparent),
            ),
          ),
          if (url != null)
            Image.network(
              url,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
              errorBuilder: (_, __, ___) => const SizedBox.expand(),
            ),
          
        ],
      ),
    );
  }
}
