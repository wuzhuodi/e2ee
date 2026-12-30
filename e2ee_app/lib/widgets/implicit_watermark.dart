import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../screen_security.dart';

/// 强制屏幕保护激活期间叠加的全屏低可见度暗纹水印（Stealth Visual Watermark）。
///
/// - 正常阅读时肉眼近乎不可见（浅色模式黑色 alpha=0.03，深色模式白色 alpha=0.04）；
/// - 截屏或物理拍屏后经对比度拉伸、反相或 CLAHE 局部直方图均衡可清晰还原账号与服务器标识；
/// - 使用 `IgnorePointer` + `RepaintBoundary` 零交互影响且避免额外重绘开销。
class ImplicitWatermarkOverlay extends StatelessWidget {
  const ImplicitWatermarkOverlay({super.key, required this.identity});

  final WatermarkIdentity identity;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _StealthWatermarkPainter(
            text: '${identity.username}\n${identity.serverDisplay}',
            color: isDark
                ? Colors.white.withValues(alpha: 0.04)
                : Colors.black.withValues(alpha: 0.03),
          ),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _StealthWatermarkPainter extends CustomPainter {
  _StealthWatermarkPainter({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: 13,
          height: 1.35,
          fontWeight: FontWeight.w500,
          letterSpacing: 0.4,
          decoration: TextDecoration.none,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: 220);

    final diag = math.sqrt(size.width * size.width + size.height * size.height);
    const stepX = 210.0;
    const stepY = 125.0;

    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(-26 * math.pi / 180);

    var row = 0;
    for (double y = -diag / 2; y < diag / 2; y += stepY) {
      final offsetX = row.isEven ? 0.0 : stepX / 2;
      for (double x = -diag / 2 - stepX; x < diag / 2 + stepX; x += stepX) {
        tp.paint(canvas, Offset(x + offsetX, y));
      }
      row++;
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _StealthWatermarkPainter old) =>
      old.text != text || old.color != color;
}
