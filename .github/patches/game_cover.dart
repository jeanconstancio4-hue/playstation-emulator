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
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF45454A), AppColors.black],
              ),
            ),
            child: Center(
              child: FractionallySizedBox(
                widthFactor: 0.6,
                child: AspectRatio(aspectRatio: 1, child: DiscIcon()),
              ),
            ),
          ),
          if (url != null)
            Image.network(
              url,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
              errorBuilder: (_, __, ___) => const SizedBox.expand(),
            ),
          Positioned(
            right: 8,
            bottom: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.blue,
                borderRadius: BorderRadius.circular(3),
              ),
              child: Text(
                format,
                style: const TextStyle(
                  color: AppColors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
