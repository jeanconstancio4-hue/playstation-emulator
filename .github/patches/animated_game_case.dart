import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Estojo de PS1 em estilo 2D, seguindo a referência enviada.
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
    duration: const Duration(seconds: 14),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => CustomPaint(
            painter: _Ps1CasePainter(progress: _controller.value, title: widget.title),
            size: Size.infinite,
          ),
        ),
      );
}

class _Ps1CasePainter extends CustomPainter {
  const _Ps1CasePainter({required this.progress, required this.title});
  final double progress;
  final String title;

  double _phase(double start, double end) =>
      Curves.easeInOutCubic.transform(((progress - start) / (end - start)).clamp(0.0, 1.0));

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = size.width, h = size.height;
    // Ciclo: estojo fechado, abertura lateral, disco exposto/ejetado e fechamento.
    final open = progress < .10 ? 0.0
        : progress < .27 ? _phase(.10, .27)
        : progress < .78 ? 1.0
        : progress < .94 ? 1.0 - _phase(.78, .94) : 0.0;
    final eject = progress < .34 ? 0.0
        : progress < .48 ? _phase(.34, .48)
        : progress < .70 ? 1.0
        : progress < .82 ? 1.0 - _phase(.70, .82) : 0.0;

    final box = Rect.fromLTWH(w * .17, h * .20, w * .66, h * .60);
    final corner = Radius.circular(math.max(3.0, h * .025).toDouble());
    final base = RRect.fromRectAndRadius(box, corner);

    // Sombra discreta para manter o objeto destacado sem mudar o formato.
    canvas.drawRRect(
      RRect.fromRectAndRadius(box.shift(Offset(0, h * .025)), corner),
      Paint()..color = Colors.black.withOpacity(.22)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );

    // Corpo preto fixo do estojo.
    canvas.drawRRect(base, Paint()..color = const Color(0xFF111016));
    canvas.drawRRect(
      RRect.fromRectAndRadius(box.deflate(w * .012), corner),
      Paint()..color = const Color(0xFF24212D)..style = PaintingStyle.stroke..strokeWidth = 1.2,
    );

    // Disco roxo no centro; sai suavemente para a direita quando a tampa abre.
    final discRadius = h * .235;
    final discCenter = Offset(w * (.50 + .39 * eject), h * .50);
    _drawDisc(canvas, discCenter, discRadius);

    // Tampa fechada vira uma lombada lateral roxa, como no vídeo de referência.
    if (open < .995) {
      final coverWidth = box.width * (1 - open * .90);
      final cover = Rect.fromLTWH(box.left, box.top, math.max(1.0, coverWidth).toDouble(), box.height);
      final coverPaint = Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF4D32A0), Color(0xFF9B79FF), Color(0xFF39216F)],
        ).createShader(box);
      canvas.drawRRect(RRect.fromRectAndRadius(cover, corner), coverPaint);
      canvas.drawRRect(
        RRect.fromRectAndRadius(cover, corner),
        Paint()..color = const Color(0xFFC3B0FF)..style = PaintingStyle.stroke..strokeWidth = 1.4,
      );
      if (open > .05) {
        final flap = Path()
          ..moveTo(box.right - w * .012, box.top)
          ..lineTo(box.right + w * .085, box.top + h * .055)
          ..lineTo(box.right + w * .085, box.bottom - h * .055)
          ..lineTo(box.right - w * .012, box.bottom)
          ..close();
        canvas.drawPath(flap, Paint()
          ..shader = const LinearGradient(
            colors: [Color(0xFF8F6BEE), Color(0xFF38216F)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ).createShader(box));
        canvas.drawPath(flap, Paint()..color = const Color(0xFFB79BFF)..style = PaintingStyle.stroke..strokeWidth = 1);
      }
      if (open < .12) {
        final tp = TextPainter(
          text: TextSpan(text: title.toUpperCase(), style: const TextStyle(
            color: Color(0xFFEDE7FF), fontSize: 8, fontWeight: FontWeight.w800, letterSpacing: .8)),
          textDirection: TextDirection.ltr, maxLines: 1, ellipsis: '…',
        )..layout(maxWidth: box.width * .76);
        tp.paint(canvas, Offset(box.center.dx - tp.width / 2, box.center.dy - tp.height / 2));
      }
    } else {
      // A borda roxa permanece visível no estojo aberto.
      canvas.drawRRect(base, Paint()..color = const Color(0xFF8061D8)..style = PaintingStyle.stroke..strokeWidth = 1.5);
    }
  }

  void _drawDisc(Canvas canvas, Offset center, double radius) {
    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawCircle(center, radius, Paint()
      ..shader = const RadialGradient(
        colors: [Color(0xFF211A35), Color(0xFFB6A0FF), Color(0xFF7656D5), Color(0xFFD8CCFF), Color(0xFF49318F)],
        stops: [0, .16, .48, .82, 1],
      ).createShader(rect));
    canvas.drawCircle(center, radius * .94, Paint()
      ..color = const Color(0xFFE0D5FF)..style = PaintingStyle.stroke..strokeWidth = 1.2);
    canvas.drawCircle(center, radius * .19, Paint()..color = const Color(0xFF171321));
    canvas.drawCircle(center, radius * .105, Paint()..color = const Color(0xFFD8D0F0));
  }

  @override
  bool shouldRepaint(covariant _Ps1CasePainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.title != title;
}
