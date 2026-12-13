import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// Animação de arranque do kit de marca (images/julaju_marca/splash):
/// uma gota cai, faz ondas e salpicos, e o logo emerge do impacto; depois
/// um brilho passa no logo, aparece "ÁGUA FILTRADA" e a barra enche.
/// Com "reduzir movimento" ativo, mostra o logo parado e termina logo.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

/// Cores do kit.
abstract final class _C {
  static const blue = Color(0xFF0C62FF);
  static const sky = Color(0xFF52C8FF);
  static const navy = Color(0xFF0A1A7A);
  static const deep = Color(0xFF0A22C9);
  static const silver = Color(0xFF9AA6B6);
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  /// Duração total do HTML até a barra encher (4,3 s).
  static const _total = 4300;

  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _total),
  );
  bool _reduced = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.isAnimating || _c.isCompleted) return;
    _reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    precacheImage(const AssetImage('assets/branding/logo.png'), context);
    if (_reduced) {
      Future<void>.delayed(const Duration(milliseconds: 600), () {
        if (mounted) widget.onDone();
      });
      return;
    }
    _c.forward().whenComplete(() {
      if (mounted) widget.onDone();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// Progresso (0–1) de um troço [start, start+length] em ms.
  double _seg(double ms, int start, int length, [Curve curve = Curves.linear]) {
    final t = ((ms - start) / length).clamp(0.0, 1.0);
    return curve.transform(t);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: DecoratedBox(
        // radial-gradient(120% 70% at 50% 44%, #fff, #f1f7ff 45%, #d9e9ff)
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.12),
            radius: 1.1,
            colors: [Color(0xFFFFFFFF), Color(0xFFF1F7FF), Color(0xFFD9E9FF)],
            stops: [0, 0.45, 1],
          ),
        ),
        child: LayoutBuilder(
          builder: (context, box) {
            final size = box.biggest;
            if (_reduced) return _logo(size, opacity: 1, scale: 1, blur: 0);
            return AnimatedBuilder(
              animation: _c,
              builder: (context, _) {
                final ms = _c.value * _total;
                return Stack(
                  children: [
                    Positioned.fill(
                      child: CustomPaint(painter: _ImpactPainter(ms)),
                    ),
                    _emergingLogo(size, ms),
                    _tag(size, ms),
                    _bar(size, ms),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }

  /// O logo emerge do impacto (0,86 s – 1,91 s), com desfoque a sair.
  Widget _emergingLogo(Size size, double ms) {
    final t = _seg(ms, 860, 1050);
    final grow = const Cubic(.2, 1.35, .35, 1).transform(t);
    final opacity = (t / .35).clamp(0.0, 1.0);
    // Flutuação suave depois de assente (a partir de 2 s).
    final floatT = ms < 2000 ? 0.0 : math.sin((ms - 2000) / 3200 * math.pi);
    return _logo(
      size,
      opacity: opacity,
      scale: .5 + .5 * grow,
      blur: 14 * (1 - t),
      lift: (.06 * (1 - grow)) - .013 * floatT,
      shine: _seg(ms, 2050, 1100, const Cubic(.4, .1, .3, 1)),
    );
  }

  Widget _logo(
    Size size, {
    required double opacity,
    required double scale,
    required double blur,
    double lift = 0,
    double shine = 0,
  }) {
    final width = size.width * .88;
    final height = width * 978 / 1522;
    Widget logo = Image.asset(
      'assets/branding/logo.png',
      width: width,
      height: height,
      semanticLabel: 'Jolaju',
    );
    if (shine > 0 && shine < 1) {
      // Brilho que atravessa o logo da direita para a esquerda.
      logo = Stack(
        children: [
          logo,
          ShaderMask(
            blendMode: BlendMode.srcATop,
            shaderCallback: (rect) {
              final x = 1.3 - 1.6 * shine;
              return LinearGradient(
                begin: Alignment(x * 2 - 1 - .4, -.3),
                end: Alignment(x * 2 - 1 + .4, .3),
                colors: const [
                  Color(0x00FFFFFF),
                  Color(0xF2FFFFFF),
                  Color(0x00FFFFFF),
                ],
              ).createShader(rect);
            },
            child: logo,
          ),
        ],
      );
    }
    if (blur > .2) {
      logo = ImageFiltered(
        imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: logo,
      );
    }
    return Positioned(
      left: (size.width - width) / 2,
      top: size.height * .44 - height / 2 + lift * height,
      child: Opacity(
        opacity: opacity,
        child: Transform.scale(scale: scale, child: logo),
      ),
    );
  }

  /// "ÁGUA FILTRADA" (2,2 s – 3,0 s).
  Widget _tag(Size size, double ms) {
    final t = _seg(ms, 2200, 800, const Cubic(.2, .8, .2, 1));
    return Positioned(
      left: 0,
      right: 0,
      top: size.height * .67 + (1 - t) * size.width * .03,
      child: Opacity(
        opacity: .88 * t,
        child: Text(
          'ÁGUA FILTRADA',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: _C.navy,
            fontWeight: FontWeight.w600,
            fontSize: size.width * .037,
            letterSpacing: size.width * .037 * .42,
          ),
        ),
      ),
    );
  }

  /// Barra de carregamento (aparece a 2,3 s e enche de 2,4 s a 4,3 s).
  Widget _bar(Size size, double ms) {
    final show = _seg(ms, 2300, 500);
    final fill = _seg(ms, 2400, 1900, const Cubic(.5, .1, .3, 1));
    final h = size.width * .011;
    return Positioned(
      left: size.width * .28,
      right: size.width * .28,
      bottom: size.height * .09,
      child: Opacity(
        opacity: show,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(h),
          child: Container(
            height: h,
            color: _C.blue.withValues(alpha: .14),
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: fill,
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [_C.sky, _C.blue, _C.deep],
                    stops: [0, .6, 1],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Gota a cair, clarão, ondas em elipse e salpicos no ponto de impacto.
class _ImpactPainter extends CustomPainter {
  _ImpactPainter(this.ms);

  final double ms;

  static double _seg(double ms, int start, int length) =>
      ((ms - start) / length).clamp(0.0, 1.0);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final impact = Offset(w / 2, h * .44);

    // Clarão (0,78 s – 2,08 s).
    final f = _seg(ms, 780, 1300);
    if (f > 0 && f < 1) {
      final scale = .1 + .9 * Curves.easeOut.transform(f);
      final opacity = f < .25 ? f / .25 : 1 - (f - .25) / .75;
      final r = w * .55 * scale;
      canvas.drawCircle(
        impact,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [
              _C.sky.withValues(alpha: .55 * opacity),
              _C.blue.withValues(alpha: .15 * opacity),
              _C.blue.withValues(alpha: 0),
            ],
            stops: const [0, .55, .72],
          ).createShader(Rect.fromCircle(center: impact, radius: r)),
      );
    }

    // Ondas (três, desfasadas).
    const rings = [
      (780, _C.sky, 2.2),
      (980, _C.sky, 1.6),
      (1200, _C.blue, 1.2),
    ];
    for (final (start, color, stroke) in rings) {
      final t = _seg(ms, start, 1900);
      if (t <= 0 || t >= 1) continue;
      final s = .08 + 6.92 * const Cubic(.15, .6, .3, 1).transform(t);
      canvas.drawOval(
        Rect.fromCenter(
          center: impact,
          width: w * .2 * s,
          height: h * (6.4 / 190) * s,
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..color = color.withValues(alpha: .95 * (1 - t)),
      );
    }

    // Salpicos (0,8 s – 1,8 s).
    const drops = [
      (-.30, .11, 800),
      (-.17, .15, 840),
      (-.07, .18, 820),
      (.09, .17, 830),
      (.20, .14, 860),
      (.33, .10, 810),
    ];
    for (final (dx, up, start) in drops) {
      final t = _seg(ms, start, 1000);
      if (t <= 0 || t >= 1) continue;
      final Offset pos;
      double scale;
      if (t < .45) {
        final k = t / .45;
        pos = Offset(dx * .62 * k * w, -up * k * w);
        scale = .5 + .5 * k;
      } else {
        final k = (t - .45) / .55;
        pos = Offset(
          (dx * .62 + (dx - dx * .62) * k) * w,
          (-up + (up * 1.12) * k) * w,
        );
        scale = 1 - .3 * k;
      }
      final opacity = t < .45 ? 1.0 : 1 - (t - .45) / .55;
      _drop(canvas, impact + pos, w * .024 * scale, opacity, stroke: false);
    }

    // Gota a cair (0 – 0,8 s), achata e desaparece no impacto.
    final d = _seg(ms, 0, 800);
    if (d < 1) {
      final fall = const Cubic(.55, .05, 1, .5).transform(d);
      final y = -h * .10 + (h * .44 + h * .10) * fall;
      final squash = d < .88
          ? 1.12 + .23 * (d / .88)
          : 1.35 - 1.2 * ((d - .88) / .12);
      final widen = d < .88
          ? .9 - .1 * (d / .88)
          : .8 + 1.0 * ((d - .88) / .12);
      final opacity = d < .88 ? 1.0 : 1 - (d - .88) / .12;
      canvas.save();
      canvas.translate(w / 2, y);
      canvas.scale(widen, squash);
      _drop(canvas, Offset.zero, w * .055, opacity, stroke: true);
      canvas.restore();
    }
  }

  /// Gota com o gradiente do kit; [r] é a meia-largura.
  void _drop(
    Canvas canvas,
    Offset c,
    double r,
    double opacity, {
    required bool stroke,
  }) {
    if (opacity <= 0) return;
    final path = Path()
      ..moveTo(c.dx, c.dy - r * 1.41)
      ..cubicTo(
        c.dx,
        c.dy - r * 1.41,
        c.dx - r,
        c.dy - r * .12,
        c.dx - r,
        c.dy + r * .53,
      )
      ..arcToPoint(
        Offset(c.dx + r, c.dy + r * .53),
        radius: Radius.circular(r),
        clockwise: false,
      )
      ..cubicTo(
        c.dx + r,
        c.dy - r * .12,
        c.dx,
        c.dy - r * 1.41,
        c.dx,
        c.dy - r * 1.41,
      )
      ..close();
    final bounds = path.getBounds();
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            const Color(0xFF7FD8FF).withValues(alpha: opacity),
            _C.blue.withValues(alpha: opacity),
            _C.deep.withValues(alpha: opacity),
          ],
        ).createShader(bounds),
    );
    if (stroke) {
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * .13
          ..color = _C.silver.withValues(alpha: opacity),
      );
      // Reflexo.
      canvas.drawArc(
        Rect.fromCircle(
          center: Offset(c.dx - r * .2, c.dy + r * .5),
          radius: r * .55,
        ),
        math.pi * .55,
        math.pi * .45,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = r * .17
          ..color = Colors.white.withValues(alpha: .85 * opacity),
      );
    }
  }

  @override
  bool shouldRepaint(_ImpactPainter old) => old.ms != ms;
}
