import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../theme/app_theme.dart';

/// Sculptural faceted geometric evolution emblem (Gorilla, Flamingo, or Summit)
/// set inside an architectural altitude progress ring.
class EvolutionCharacter extends StatefulWidget {
  final bool isFemale;
  final String? totem; // 'gorilla' | 'flamingo' | 'summit'
  final int level;
  final double growthFactor; // 0.0 -> 1.0
  final double levelProgress; // 0.0 -> 1.0 (for altitude progress ring)
  final int streakTier; // 0..3
  final double maxHeight;
  final bool showAura;

  const EvolutionCharacter({
    super.key,
    required this.isFemale,
    this.totem,
    required this.level,
    required this.growthFactor,
    this.levelProgress = 0.0,
    this.streakTier = 1,
    this.maxHeight = 160,
    this.showAura = true,
  });

  String get resolvedTotem {
    final t = totem?.toLowerCase();
    if (t == 'gorilla' || t == 'flamingo' || t == 'summit') return t!;
    return isFemale ? 'flamingo' : 'gorilla';
  }

  @override
  State<EvolutionCharacter> createState() => _EvolutionCharacterState();
}

class _EvolutionCharacterState extends State<EvolutionCharacter>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3400),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Color _tierAccent() {
    switch (widget.streakTier) {
      case 0:
        return AppColors.textSecondary;
      case 1:
        return AppColors.emerald;
      case 2:
        return AppColors.amber;
      default:
        return AppColors.cyan;
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = _tierAccent();
    final totem = widget.resolvedTotem;

    return SizedBox(
      width: widget.maxHeight,
      height: widget.maxHeight,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: widget.growthFactor.clamp(0.0, 1.0)),
        duration: const Duration(milliseconds: 650),
        curve: Curves.easeOutCubic,
        builder: (context, animatedGrowth, _) {
          return AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final phase = _controller.value * 2 * math.pi;
              final floatY = math.sin(phase) * 2.2;
              final emblemScale = 0.68 + animatedGrowth * 0.30;

              return Stack(
                alignment: Alignment.center,
                children: [
                  // Architectural altitude ring & subtle ambient glow
                  if (widget.showAura)
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _AltitudeRingPainter(
                          accent: accent,
                          progress: widget.levelProgress.clamp(0.0, 1.0),
                          phase: phase,
                          tier: widget.streakTier,
                        ),
                      ),
                    ),

                  // Sculpted geometric emblem
                  Transform.translate(
                    offset: Offset(0, floatY),
                    child: SizedBox(
                      width: widget.maxHeight * 0.78 * emblemScale,
                      height: widget.maxHeight * 0.78 * emblemScale,
                      child: CustomPaint(
                        painter: totem == 'flamingo'
                            ? _FacetedFlamingoPainter(
                                growth: animatedGrowth,
                                level: widget.level,
                                accent: accent,
                              )
                            : totem == 'summit'
                                ? _FacetedSummitPainter(
                                    growth: animatedGrowth,
                                    level: widget.level,
                                    accent: accent,
                                  )
                                : _FacetedGorillaPainter(
                                    growth: animatedGrowth,
                                    level: widget.level,
                                    accent: accent,
                                  ),
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _AltitudeRingPainter extends CustomPainter {
  final Color accent;
  final double progress;
  final double phase;
  final int tier;

  _AltitudeRingPainter({
    required this.accent,
    required this.progress,
    required this.phase,
    required this.tier,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) / 2) - 4;

    // Subtle deep radial glow behind totem
    final glowAlpha = 0.14 + math.sin(phase) * 0.03;
    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          accent.withValues(alpha: glowAlpha),
          accent.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, glowPaint);

    // Outer hairline ring
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = AppColors.line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );

    // Inner subtle compass ticks (12 precision ticks)
    final tickPaint = Paint()
      ..color = AppColors.lineStrong.withValues(alpha: 0.8)
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;
    for (int i = 0; i < 12; i++) {
      final a = (i * 30.0 - 90.0) * math.pi / 180.0;
      final inner = radius - (i % 3 == 0 ? 8.5 : 5.0);
      final outer = radius - 2.5;
      canvas.drawLine(
        Offset(center.dx + math.cos(a) * inner, center.dy + math.sin(a) * inner),
        Offset(center.dx + math.cos(a) * outer, center.dy + math.sin(a) * outer),
        tickPaint,
      );
    }

    // Active progress arc
    if (progress > 0.01) {
      final arcRect = Rect.fromCircle(center: center, radius: radius);
      final arcPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round
        ..shader = SweepGradient(
          startAngle: -math.pi / 2,
          endAngle: -math.pi / 2 + 2 * math.pi,
          colors: [accent.withValues(alpha: 0.35), accent],
        ).createShader(arcRect);
      canvas.drawArc(arcRect, -math.pi / 2, 2 * math.pi * progress, false, arcPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _AltitudeRingPainter old) =>
      old.accent != accent || old.progress != progress || old.phase != phase || old.tier != tier;
}

/// Low-poly faceted athletic Silverback Gorilla bust emblem.
class _FacetedGorillaPainter extends CustomPainter {
  final double growth;
  final int level;
  final Color accent;

  _FacetedGorillaPainter({
    required this.growth,
    required this.level,
    required this.accent,
  });

  void _poly(Canvas c, List<Offset> pts, Color color, {Color? stroke}) {
    final p = Path()..addPolygon(pts, true);
    c.drawPath(p, Paint()..color = color..isAntiAlias = true);
    if (stroke != null) {
      c.drawPath(
        p,
        Paint()
          ..color = stroke
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8
          ..isAntiAlias = true,
      );
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 120, size.height / 120);

    final isApex = level >= 10;
    final isMid = level >= 5;
    final shoulderW = 36.0 + growth * 14.0;

    final darkSlate = const Color(0xFF18201C);
    final midSlate = isApex ? const Color(0xFF475550) : const Color(0xFF28332E);
    final lightSilver = isApex ? const Color(0xFFB8C7BF) : const Color(0xFF53635B);
    final highlight = isApex ? const Color(0xFFE6EFEA) : const Color(0xFF7B8E84);
    final edge = accent.withValues(alpha: 0.25);

    // Broad geometric shoulders / bust (widens with growth)
    _poly(canvas, [
      Offset(60 - shoulderW, 108),
      Offset(60 - shoulderW * 0.78, 72),
      const Offset(42, 62),
      const Offset(60, 74),
      const Offset(44, 108),
    ], darkSlate, stroke: edge);

    _poly(canvas, [
      Offset(60 + shoulderW, 108),
      Offset(60 + shoulderW * 0.78, 72),
      const Offset(78, 62),
      const Offset(60, 74),
      const Offset(76, 108),
    ], darkSlate, stroke: edge);

    // Silverback mantle / upper trapezius facets (Stage 1 & 2)
    if (isMid) {
      _poly(canvas, [
        Offset(60 - shoulderW * 0.78, 72),
        const Offset(44, 58),
        const Offset(60, 68),
        const Offset(36, 94),
      ], isApex ? highlight : lightSilver);
      _poly(canvas, [
        Offset(60 + shoulderW * 0.78, 72),
        const Offset(76, 58),
        const Offset(60, 68),
        const Offset(84, 94),
      ], isApex ? lightSilver : midSlate);
    }

    // Core sternum chevron
    _poly(canvas, const [
      Offset(60, 70),
      Offset(44, 108),
      Offset(60, 114),
      Offset(76, 108),
    ], midSlate, stroke: edge);

    _poly(canvas, const [
      Offset(60, 76),
      Offset(50, 96),
      Offset(60, 106),
      Offset(70, 96),
    ], accent.withValues(alpha: isApex ? 0.34 : 0.18));

    // Crown / sagittal crest (sharpens at Stage 2)
    final crestY = isApex ? 10.0 : (isMid ? 15.0 : 20.0);
    _poly(canvas, [
      Offset(60, crestY),
      const Offset(42, 28),
      const Offset(60, 34),
    ], highlight);
    _poly(canvas, [
      Offset(60, crestY),
      const Offset(78, 28),
      const Offset(60, 34),
    ], lightSilver);

    // Cranium & cheeks
    _poly(canvas, const [
      Offset(42, 28),
      Offset(33, 46),
      Offset(42, 64),
      Offset(60, 56),
      Offset(60, 34),
    ], midSlate);
    _poly(canvas, const [
      Offset(78, 28),
      Offset(87, 46),
      Offset(78, 64),
      Offset(60, 56),
      Offset(60, 34),
    ], darkSlate);

    // Sculpted brow ridge
    _poly(canvas, const [
      Offset(36, 40),
      Offset(60, 35),
      Offset(84, 40),
      Offset(76, 46),
      Offset(60, 43),
      Offset(44, 46),
    ], highlight);

    // Snout & jaw
    _poly(canvas, const [
      Offset(46, 52),
      Offset(60, 46),
      Offset(74, 52),
      Offset(70, 68),
      Offset(60, 74),
      Offset(50, 68),
    ], lightSilver);
    _poly(canvas, const [
      Offset(50, 68),
      Offset(60, 74),
      Offset(70, 68),
      Offset(60, 61),
    ], midSlate);

    // Geometric optical accents (sharp angular eyes — not childish dots)
    _poly(canvas, const [
      Offset(44, 47),
      Offset(54, 46),
      Offset(52, 50),
      Offset(45, 50),
    ], accent);
    _poly(canvas, const [
      Offset(76, 47),
      Offset(66, 46),
      Offset(68, 50),
      Offset(75, 50),
    ], accent);

    // Apex geometric crown stripe
    if (isApex) {
      canvas.drawLine(
        Offset(60, crestY + 2),
        const Offset(60, 33),
        Paint()
          ..color = accent
          ..strokeWidth = 1.8
          ..strokeCap = StrokeCap.round,
      );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _FacetedGorillaPainter old) =>
      old.growth != growth || old.level != level || old.accent != accent;
}

/// Low-poly origami geometric Flamingo emblem with layered wing facets.
class _FacetedFlamingoPainter extends CustomPainter {
  final double growth;
  final int level;
  final Color accent;

  _FacetedFlamingoPainter({
    required this.growth,
    required this.level,
    required this.accent,
  });

  void _poly(Canvas c, List<Offset> pts, Color color, {Color? stroke}) {
    final p = Path()..addPolygon(pts, true);
    c.drawPath(p, Paint()..color = color..isAntiAlias = true);
    if (stroke != null) {
      c.drawPath(
        p,
        Paint()
          ..color = stroke
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8
          ..isAntiAlias = true,
      );
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 120, size.height / 120);

    final isApex = level >= 10;
    final isMid = level >= 5;
    final coralLight = isApex ? const Color(0xFFFDA4AF) : const Color(0xFFFBCFE8);
    final coralMid = const Color(0xFFEC4899);
    final coralDeep = const Color(0xFF9D174D);
    final pearl = const Color(0xFFFDF2F8);

    // Architectural legs
    final legPaint = Paint()
      ..color = coralLight.withValues(alpha: 0.85)
      ..strokeWidth = 2.1
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(54, 84), const Offset(52, 112), legPaint);
    canvas.drawLine(const Offset(62, 84), const Offset(72, 98), legPaint);
    canvas.drawLine(const Offset(72, 98), const Offset(56, 102), legPaint);

    // Graceful origami S-neck
    _poly(canvas, const [
      Offset(70, 62),
      Offset(78, 40),
      Offset(70, 22),
      Offset(62, 28),
      Offset(68, 44),
      Offset(60, 64),
    ], coralLight);

    // Head & angular beak
    _poly(canvas, const [
      Offset(70, 22),
      Offset(82, 18),
      Offset(86, 26),
      Offset(74, 30),
    ], pearl);
    _poly(canvas, const [
      Offset(82, 18),
      Offset(96, 26),
      Offset(86, 26),
    ], coralLight);
    _poly(canvas, const [
      Offset(86, 26),
      Offset(96, 26),
      Offset(92, 36),
    ], const Color(0xFF18201C));

    // Geometric crest plume (Stage 2)
    if (isApex) {
      _poly(canvas, const [
        Offset(70, 22),
        Offset(60, 10),
        Offset(74, 16),
      ], accent);
    }

    // Sculpted faceted torso
    _poly(canvas, const [
      Offset(30, 68),
      Offset(54, 54),
      Offset(76, 62),
      Offset(64, 86),
      Offset(40, 84),
    ], coralMid);
    _poly(canvas, const [
      Offset(30, 68),
      Offset(40, 84),
      Offset(56, 76),
      Offset(54, 54),
    ], coralDeep);

    // Rising geometric wing plumes (grow with level & stage)
    final wingLayers = isApex ? 4 : (isMid ? 3 : 2);
    for (int i = 0; i < wingLayers; i++) {
      final spread = (i + 1) * (6.0 + growth * 5.0);
      _poly(canvas, [
        Offset(56, 62),
        Offset(32 - spread * 0.45, 58 - spread),
        Offset(46 - spread * 0.15, 70 - spread * 0.35),
      ], i == wingLayers - 1 ? accent.withValues(alpha: 0.78) : coralLight.withValues(alpha: 0.9 - i * 0.12));
    }

    // Crisp eye facet
    canvas.drawCircle(const Offset(78, 22), 1.6, Paint()..color = const Color(0xFF0A0F0C));

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _FacetedFlamingoPainter old) =>
      old.growth != growth || old.level != level || old.accent != accent;
}

/// Pure minimalist geometric Summit / Peak totem matching the Tricy brand DNA.
class _FacetedSummitPainter extends CustomPainter {
  final double growth;
  final int level;
  final Color accent;

  _FacetedSummitPainter({
    required this.growth,
    required this.level,
    required this.accent,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 120, size.height / 120);

    final peakY = 26.0 - growth * 12.0;

    // Left dark facet
    final left = Path()
      ..moveTo(12, 98)
      ..lineTo(60, peakY)
      ..lineTo(60, 98)
      ..close();
    canvas.drawPath(left, Paint()..color = const Color(0xFF1A2821));

    // Right emerald facet
    final right = Path()
      ..moveTo(60, peakY)
      ..lineTo(108, 98)
      ..lineTo(60, 98)
      ..close();
    canvas.drawPath(right, Paint()..color = AppColors.emeraldDeep);

    // Secondary ridge
    final ridge = Path()
      ..moveTo(22, 98)
      ..lineTo(44, 56)
      ..lineTo(66, 98)
      ..close();
    canvas.drawPath(ridge, Paint()..color = AppColors.emerald.withValues(alpha: 0.7));

    // Snow/white summit cap
    final cap = Path()
      ..moveTo(60, peakY)
      ..lineTo(48, peakY + 22)
      ..lineTo(60, peakY + 16)
      ..lineTo(72, peakY + 22)
      ..close();
    canvas.drawPath(cap, Paint()..color = Colors.white);

    // Ascent trail line
    if (level >= 5) {
      final trail = Path()
        ..moveTo(30, 92)
        ..lineTo(48, 72)
        ..lineTo(54, 62)
        ..lineTo(60, peakY + 18);
      canvas.drawPath(
        trail,
        Paint()
          ..color = accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _FacetedSummitPainter old) =>
      old.growth != growth || old.level != level || old.accent != accent;
}
