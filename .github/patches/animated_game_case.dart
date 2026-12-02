import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Animação decorativa da caixa de PS1 usada somente na tela de detalhes.
class AnimatedGameCase extends StatefulWidget {
  const AnimatedGameCase({super.key, required this.title});

  final String title;

  @override
  State<AnimatedGameCase> createState() => _AnimatedGameCaseState();
}

class _AnimatedGameCaseState extends State<AnimatedGameCase>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 13),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => CustomPaint(
          painter: _GameCasePainter(
            progress: _controller.value,
            title: widget.title,
          ),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _GameCasePainter extends CustomPainter {
  const _GameCasePainter({required this.progress, required this.title});

  final double progress;
  final String title;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = size.width;
    final h = size.height;
    final open = Curves.easeInOutCubic.transform(
      ((progress - .07) / .22).clamp(0.0, 1.0),
    );
    final eject = Curves.easeInOutCubic.transform(
      ((progress - .52) / .23).clamp(0.0, 1.0),
    );

    final caseRect = Rect.fromLTWH(w * .19, h * .16, w * .62, h * .68);
    final radius = Radius.circular(math.min(w, h) * .025);

    // Bandeja interna e berço do disco.
    canvas.drawRRect(
      RRect.fromRectAndRadius(caseRect, radius),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF34313F), Color(0xFF111016)],
        ).createShader(caseRect),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(caseRect.deflate(w * .018), radius),
      Paint()
        ..color = const Color(0xFF08080D)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    final trayCenter = Offset(w * .50, h * .50);
    canvas.drawCircle(
      trayCenter,
      h * .045,
      Paint()..color = const Color(0xFF8F83B8),
    );
    canvas.drawCircle(
      trayCenter,
      h * .018,
      Paint()..color = const Color(0xFF17131F),
    );

    // O CD permanece no encaixe e desliza para fora quando a caixa abre.
    final discCenter = Offset(w * (.50 + .30 * eject), h * .50);
    final discRadius = h * .235;
    _drawDisc(canvas, discCenter, discRadius, title);

    // Tampa frontal: a perspectiva simula a abertura da caixa para a esquerda.
    final hingeX = caseRect.right;
    final hingeY = caseRect.center.dy;
    final transform = Matrix4.identity()
      ..setEntry(3, 2, .0018)
      ..translate(hingeX, hingeY)
      ..rotateY(-open * 1.28)
      ..translate(-hingeX, -hingeY);
    canvas.save();
    canvas.transform(transform.storage);
    _drawPurpleCover(canvas, caseRect, radius, title);
    canvas.restore();

    // Pequenos reflexos externos dão leitura de borda ao estojo.
    final edge = Paint()
      ..color = const Color(0xFFB7A5FF).withOpacity(.75)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawRRect(
      RRect.fromRectAndRadius(caseRect, radius),
      edge,
    );
  }

  void _drawPurpleCover(Canvas canvas, Rect rect, Radius radius, String label) {
    final rrect = RRect.fromRectAndRadius(rect, radius);
    canvas.save();
    canvas.clipRRect(rrect);
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF33205F), Color(0xFF7656D9), Color(0xFF241744)],
        ).createShader(rect),
    );

    final cloudPaint = Paint();
    final clouds = <(Offset, double, Color)>[
      (Offset(rect.left + rect.width * .25, rect.top + rect.height * .25), rect.width * .42, const Color(0xCC9B82FF)),
      (Offset(rect.left + rect.width * .72, rect.top + rect.height * .32), rect.width * .38, const Color(0xAA5C8BFF)),
      (Offset(rect.left + rect.width * .48, rect.top + rect.height * .78), rect.width * .48, const Color(0xBB8B5DFF)),
      (Offset(rect.left + rect.width * .12, rect.top + rect.height * .78), rect.width * .30, const Color(0x995E43C8)),
    ];
    for (final cloud in clouds) {
      cloudPaint.shader = RadialGradient(
        colors: [cloud.$3, cloud.$3.withOpacity(0)],
      ).createShader(Rect.fromCircle(center: cloud.$1, radius: cloud.$2));
      canvas.drawCircle(cloud.$1, cloud.$2, cloudPaint);
    }
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = const Color(0xFFBBAAFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    final titlePainter = TextPainter(
      text: TextSpan(
        text: label.toUpperCase(),
        style: const TextStyle(
          color: Color(0xFFE8E1FF),
          fontSize: 9,
          fontWeight: FontWeight.w900,
          letterSpacing: 1.1,
          shadows: [Shadow(color: Colors.black87, blurRadius: 4)],
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: rect.width * .8);
    titlePainter.paint(
      canvas,
      Offset(rect.center.dx - titlePainter.width / 2, rect.top + rect.height * .08),
    );
    canvas.restore();
  }

  void _drawDisc(Canvas canvas, Offset center, double radius, String label) {
    final discRect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = const RadialGradient(
          colors: [
            Color(0xFF30264B),
            Color(0xFF9D86F2),
            Color(0xFF5941A5),
            Color(0xFFD5C9FF),
            Color(0xFF40306F),
          ],
          stops: [0, .18, .48, .82, 1],
        ).createShader(discRect),
    );
    canvas.drawCircle(
      center,
      radius * .94,
      Paint()
        ..color = const Color(0xFFD5C7FF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    canvas.drawCircle(
      center,
      radius * .20,
      Paint()..color = const Color(0xFF171321),
    );
    canvas.drawCircle(
      center,
      radius * .12,
      Paint()..color = const Color(0xFFD9D0F4),
    );
    final text = TextPainter(
      text: TextSpan(
        text: label.length > 18 ? '${label.substring(0, 17)}…' : label,
        style: TextStyle(
          color: const Color(0xFFF3EEFF),
          fontSize: math.max(6.0, radius * .105),
          fontWeight: FontWeight.w800,
          shadows: const [Shadow(color: Colors.black87, blurRadius: 3)],
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: radius * 1.35);
    text.paint(
      canvas,
      Offset(center.dx - text.width / 2, center.dy + radius * .39),
    );
  }

  @override
  bool shouldRepaint(covariant _GameCasePainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.title != title;
}
