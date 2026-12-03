import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Animação vetorial do estojo preto e do disco roxo, baseada no vídeo enviado.
class AnimatedGameCase extends StatefulWidget {
  const AnimatedGameCase({super.key, required this.title});
  final String title;
  @override
  State<AnimatedGameCase> createState() => _AnimatedGameCaseState();
}

class _AnimatedGameCaseState extends State<AnimatedGameCase>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this, duration: const Duration(milliseconds: 10500),
  )..repeat();

  @override
  void dispose() { _controller.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => CustomPaint(
        painter: _CasePainter(progress: _controller.value, title: widget.title),
        size: Size.infinite,
      ),
    ),
  );
}

class _CasePainter extends CustomPainter {
  const _CasePainter({required this.progress, required this.title});
  final double progress;
  final String title;

  double phase(double a, double b) =>
      Curves.easeOutCubic.transform(((progress-a)/(b-a)).clamp(0.0,1.0));

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w=size.width, h=size.height;
    // O ciclo segue os tempos da referência: fecha, abre, ejeta e recolhe o CD.
    final opening = progress < .10 ? 0.0 : progress < .29 ? phase(.10,.29)
      : progress < .78 ? 1.0 : progress < .94 ? 1.0-phase(.78,.94) : 0.0;
    final eject = progress < .36 ? 0.0 : progress < .51 ? phase(.36,.51)
      : progress < .72 ? 1.0 : progress < .84 ? 1.0-phase(.72,.84) : 0.0;

    final caseRect=Rect.fromLTWH(w*.12,h*.20,w*.70,h*.60);
    final radius=Radius.circular(math.max(3.0,h*.025));
    final caseR=RRect.fromRectAndRadius(caseRect,radius);
    // Bandeja/base preta, sempre retangular e estável.
    canvas.drawRRect(caseR,Paint()..color=const Color(0xFF111018));
    final inner=caseRect.deflate(math.max(2.0,w*.012));
    canvas.drawRRect(RRect.fromRectAndRadius(inner,Radius.circular(radius.x*.72)),
      Paint()..color=const Color(0xFF201E29)..style=PaintingStyle.stroke..strokeWidth=math.max(1.0,w*.004));

    // Tampa roxa: fechada cobre a bandeja; aberta fica como aba lateral em perspectiva.
    if (opening < .985) {
      final closedWidth=caseRect.width;
      final remaining=1.0-opening;
      final lidLeft=caseRect.left;
      final hingeX=caseRect.right;
      final lidRight=lidLeft+closedWidth*remaining;
      final lid=Path();
      if (opening < .02) {
        lid.addRRect(RRect.fromRectAndRadius(caseRect,radius));
      } else {
        // A borda articulada permanece presa ao lado direito da caixa.
        final flap=caseRect.width*.12*opening;
        lid.moveTo(hingeX-flap,caseRect.top);
        lid.lineTo(hingeX+flap*.78,caseRect.top+h*.055);
        lid.lineTo(hingeX+flap*.78,caseRect.bottom+h*.20);
        lid.lineTo(hingeX-flap,caseRect.bottom);
        lid.close();
      }
      final lidPaint=Paint()..shader=const LinearGradient(
        begin:Alignment.topLeft,end:Alignment.bottomRight,
        colors:[Color(0xFF49317F),Color(0xFF9271E8),Color(0xFF4C318B)],
      ).createShader(Rect.fromLTRB(lidLeft,caseRect.top,hingeX+w*.12,caseRect.bottom+h*.2));
      canvas.drawPath(lid,lidPaint);
      canvas.drawPath(lid,Paint()..color=const Color(0xFFBCA5FF)
        ..style=PaintingStyle.stroke..strokeWidth=math.max(1.0,w*.0035));

      if (opening < .10) {
        final tp=TextPainter(
          text:TextSpan(text:title.toUpperCase(),style:TextStyle(
            color:const Color(0xFFE9E1FF),fontSize:math.max(5.0,h*.035),
            fontWeight:FontWeight.w700,letterSpacing:.5)),
          textDirection:TextDirection.ltr,maxLines:1,ellipsis:'…',
        )..layout(maxWidth:caseRect.width*.72);
        tp.paint(canvas,Offset(caseRect.center.dx-tp.width/2,caseRect.center.dy-tp.height/2));
      }
    } else {
      canvas.drawRRect(caseR,Paint()..color=const Color(0xFF7655C8)
        ..style=PaintingStyle.stroke..strokeWidth=math.max(1.0,w*.004));
    }

    // CD no centro da bandeja e deslizando para fora à direita.
    final r=h*.235;
    final center=Offset(caseRect.center.dx+w*.43*eject,caseRect.center.dy);
    final discRect=Rect.fromCircle(center:center,radius:r);
    // Rotaciona o disco continuamente em torno do próprio centro.
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(progress * math.pi * 2);
    canvas.drawCircle(Offset.zero,r,Paint()..shader=const RadialGradient(
      colors:[Color(0xFF171322),Color(0xFF6C50B8),Color(0xFFD0C0FF),Color(0xFF8062D7),Color(0xFF38245F)],
      stops:[0,.13,.38,.76,1],
    ).createShader(Rect.fromCircle(center:Offset.zero,radius:r)));
    canvas.drawCircle(Offset.zero,r*.94,Paint()..color=const Color(0xFFE2D8FF)
      ..style=PaintingStyle.stroke..strokeWidth=math.max(1.0,w*.003));
    canvas.drawCircle(Offset.zero,r*.18,Paint()..color=const Color(0xFF17131F));
    canvas.drawCircle(Offset.zero,r*.105,Paint()..color=const Color(0xFFDCD3F2));
    final label=TextPainter(
      text:TextSpan(text:title,style:TextStyle(color:Colors.white.withOpacity(.88),
        fontSize:math.max(4.0,h*.025),fontWeight:FontWeight.w500)),
      textDirection:TextDirection.ltr,maxLines:1,ellipsis:'…',
    )..layout(maxWidth:r*1.45);
    label.paint(canvas,Offset(-label.width/2,r*.28));
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CasePainter old) =>
      old.progress!=progress || old.title!=title;
}
