import 'package:material_ui/material_ui.dart';
import '../theme/app_theme.dart';

/// Razor-sharp mathematical vector rendering of the Tricy emblem:
/// faceted emerald arrow-mountain + pure white climber with backpack and cap.
class TricyLogo extends StatelessWidget {
  final double width;
  final double? height;
  final bool showGlow;

  const TricyLogo({
    super.key,
    this.width = 160,
    this.height,
    this.showGlow = true,
  });

  @override
  Widget build(BuildContext context) {
    final h = height ?? (width * (440 / 840));
    return SizedBox(
      width: width,
      height: h,
      child: CustomPaint(
        painter: _TricyLogoPainter(showGlow: showGlow),
      ),
    );
  }
}

/// Framed obsidian badge holding a large, bold, ultra-sharp Tricy emblem.
class TricyLogoBadge extends StatelessWidget {
  final double size;
  final double borderRadius;

  const TricyLogoBadge({
    super.key,
    this.size = 116,
    this.borderRadius = 26,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        gradient: const RadialGradient(
          center: Alignment(0, -0.1),
          radius: 0.9,
          colors: [Color(0xFF0E1D14), Color(0xFF060A07), Color(0xFF030504)],
        ),
        border: Border.all(color: AppColors.emeraldBorder, width: 1.3),
        boxShadow: [
          BoxShadow(
            color: AppColors.emerald.withValues(alpha: 0.22),
            blurRadius: 28,
            spreadRadius: 1,
          ),
        ],
      ),
      padding: EdgeInsets.all(size * 0.08),
      child: Center(
        child: TricyLogo(
          width: size * 0.88,
          showGlow: true,
        ),
      ),
    );
  }
}

class _TricyLogoPainter extends CustomPainter {
  final bool showGlow;

  const _TricyLogoPainter({required this.showGlow});

  @override
  void paint(Canvas canvas, Size size) {
    // Original canonical viewBox: 840 x 440
    // Content spans X=27..812 (W=785), Y=26..405 (H=379)
    final sx = size.width / 800.0;
    final sy = size.height / 400.0;
    final s = sx < sy ? sx : sy;

    final dx = (size.width - 785.0 * s) / 2.0 - 27.0 * s;
    final dy = (size.height - 379.0 * s) / 2.0 - 26.0 * s;

    canvas.save();
    canvas.translate(dx, dy);
    canvas.scale(s, s);

    if (showGlow) {
      final emeraldGlow = Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFF22C55E).withValues(alpha: 0.24),
            const Color(0xFF22C55E).withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromCircle(center: const Offset(460, 195), radius: 225));
      canvas.drawCircle(const Offset(460, 195), 225, emeraldGlow);
    }

    // 1. Faceted emerald mountain with upward arrow
    final mtnPath = Path()
      ..moveTo(27, 405)
      ..lineTo(256, 220)
      ..lineTo(296, 247)
      ..lineTo(338, 277)
      ..lineTo(327, 254)
      ..lineTo(345, 236)
      ..lineTo(299, 244)
      ..lineTo(395, 173)
      ..lineTo(430, 130)
      ..lineTo(472, 96)
      ..lineTo(532, 26)
      ..lineTo(812, 368)
      ..lineTo(583, 204)
      ..lineTo(465, 290)
      ..lineTo(557, 198)
      ..lineTo(585, 135)
      ..lineTo(532, 82)
      ..lineTo(440, 165)
      ..lineTo(486, 165)
      ..lineTo(360, 319)
      ..lineTo(272, 317)
      ..lineTo(170, 378)
      ..lineTo(255, 298)
      ..lineTo(307, 292)
      ..lineTo(255, 258)
      ..close();

    final mtnPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment(0.08, -1.0),
        end: Alignment(-0.2, 1.0),
        colors: [Color(0xFF2CD660), Color(0xFF19A03C), Color(0xFF0D6824)],
        stops: [0.0, 0.52, 1.0],
      ).createShader(const Rect.fromLTWH(27, 26, 785, 379))
      ..isAntiAlias = true;
    canvas.drawPath(mtnPath, mtnPaint);

    // Subtle ridge bevel clipped to mountain
    canvas.save();
    canvas.clipPath(mtnPath);
    final bevelPath = Path()
      ..moveTo(532, 26)
      ..lineTo(472, 96)
      ..lineTo(430, 130)
      ..lineTo(395, 173)
      ..lineTo(299, 244)
      ..lineTo(364, 210)
      ..lineTo(446, 142)
      ..lineTo(532, 56)
      ..lineTo(615, 156)
      ..close();
    final bevelPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          const Color(0xFFA7F3D0).withValues(alpha: 0.34),
          const Color(0xFFA7F3D0).withValues(alpha: 0.0),
        ],
      ).createShader(const Rect.fromLTWH(299, 26, 316, 218));
    canvas.drawPath(bevelPath, bevelPaint);
    canvas.restore();

    // 2. Crisp climber white halo
    if (showGlow) {
      final climberHalo = Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.white.withValues(alpha: 0.36),
            Colors.white.withValues(alpha: 0.08),
            Colors.white.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.52, 1.0],
        ).createShader(Rect.fromCircle(center: const Offset(355, 130), radius: 80));
      canvas.drawCircle(const Offset(355, 130), 80, climberHalo);
    }

    // 3. Pure white climber silhouette
    final climberPath = Path()
      ..moveTo(361, 72)
      ..cubicTo(365, 67, 375, 67, 379, 72)
      ..lineTo(387, 76)
      ..lineTo(381, 79)
      ..cubicTo(383, 83, 383, 89, 379, 94)
      ..lineTo(372, 96)
      ..lineTo(372, 100)
      ..cubicTo(380, 104, 388, 111, 397, 115)
      ..lineTo(419, 122)
      ..cubicTo(424, 122, 431, 124, 433, 127)
      ..lineTo(427, 130)
      ..lineTo(424, 135)
      ..lineTo(418, 129)
      ..lineTo(401, 126)
      ..lineTo(383, 121)
      ..lineTo(370, 114)
      ..lineTo(365, 127)
      ..lineTo(363, 133)
      ..lineTo(384, 132)
      ..cubicTo(390, 132, 392, 137, 390, 144)
      ..lineTo(385, 174)
      ..lineTo(394, 173)
      ..lineTo(381, 185)
      ..lineTo(369, 193)
      ..lineTo(369, 181)
      ..lineTo(373, 164)
      ..lineTo(374, 148)
      ..lineTo(356, 155)
      ..lineTo(343, 158)
      ..lineTo(329, 192)
      ..lineTo(315, 225)
      ..lineTo(317, 231)
      ..lineTo(299, 243)
      ..lineTo(294, 239)
      ..lineTo(298, 228)
      ..lineTo(304, 221)
      ..lineTo(311, 196)
      ..lineTo(318, 176)
      ..lineTo(321, 156)
      ..lineTo(322, 141)
      ..lineTo(321, 134)
      ..lineTo(316, 134)
      ..lineTo(314, 144)
      ..lineTo(310, 143)
      ..lineTo(312, 133)
      ..cubicTo(307, 130, 307, 122, 308, 118)
      ..lineTo(305, 114)
      ..cubicTo(307, 104, 313, 95, 320, 89)
      ..cubicTo(322, 82, 330, 78, 340, 79)
      ..cubicTo(346, 80, 350, 84, 352, 88)
      ..lineTo(359, 88)
      ..lineTo(359, 79)
      ..cubicTo(358, 76, 359, 74, 361, 72)
      ..close();

    canvas.drawPath(
      climberPath,
      Paint()
        ..color = Colors.white
        ..isAntiAlias = true,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TricyLogoPainter old) => old.showGlow != showGlow;
}
