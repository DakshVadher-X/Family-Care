import 'dart:math' as math;
import 'package:flutter/material.dart';

class PulseBackgroundPainter extends CustomPainter {
  final double animationValue; // 0.0 to 1.0 continuously
  final bool isDark;

  PulseBackgroundPainter({required this.animationValue, this.isDark = true});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.5, size.height * 0.42);

    // 1. Draw glowing concentric pulse rings around logo center
    for (int i = 0; i < 3; i++) {
      final ringProgress = (animationValue + (i * 0.333)) % 1.0;
      final radius = 60.0 + (ringProgress * 180.0);
      final opacity = (1.0 - ringProgress).clamp(0.0, 1.0) * 0.25;

      final ringPaint = Paint()
        ..color = (isDark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB))
            .withValues(alpha: opacity * 0.7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5 + (1.0 - ringProgress) * 2;

      canvas.drawCircle(center, radius, ringPaint);
    }

    // 2. Draw ECG Heartbeat Line across center-lower canvas
    final ecgY = size.height * 0.72;
    final ecgPath = Path();
    ecgPath.moveTo(0, ecgY);

    final width = size.width;
    for (double x = 0; x <= width; x += 2) {
      double yOffset = 0.0;
      // Position pulse burst around screen center
      final relativeX = (x / width);
      final pulseCenter =
          (animationValue * 1.4) - 0.2; // Move pulse across width
      final distance = (relativeX - pulseCenter).abs();

      if (distance < 0.12) {
        final phase = (1.0 - (distance / 0.12));
        yOffset = math.sin(phase * math.pi * 3) * 24.0 * phase;
      }

      ecgPath.lineTo(x, ecgY + yOffset);
    }

    final ecgPaint = Paint()
      ..shader = LinearGradient(
        colors: [
          Colors.transparent,
          isDark ? const Color(0xFF3B82F6) : const Color(0xFF2563EB),
          isDark ? const Color(0xFFEF4444) : const Color(0xFFDC2626),
          Colors.transparent,
        ],
        stops: const [0.0, 0.4, 0.6, 1.0],
      ).createShader(Rect.fromLTWH(0, ecgY - 30, width, 60))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;

    canvas.drawPath(ecgPath, ecgPaint);

    // 3. Draw ambient floating particles representing family members node network
    final particleCount = 14;
    final particlePaint = Paint()
      ..color = (isDark ? Colors.white : const Color(0xFF1E3A8A)).withValues(
        alpha: 0.15,
      )
      ..style = PaintingStyle.fill;

    final linePaint = Paint()
      ..color = (isDark ? const Color(0xFF0D9488) : const Color(0xFF2563EB))
          .withValues(alpha: 0.12)
      ..strokeWidth = 1.0;

    final List<Offset> points = [];

    for (int i = 0; i < particleCount; i++) {
      final angle =
          (i * (2 * math.pi / particleCount)) +
          (animationValue * math.pi * 2 * 0.1);
      final distRadius =
          120.0 + math.sin(animationValue * math.pi * 2 + i) * 40.0;
      final px = center.dx + math.cos(angle) * distRadius;
      final py = center.dy + math.sin(angle * 1.5) * distRadius * 0.8;
      final pOffset = Offset(px, py);
      points.add(pOffset);

      final radius = 3.0 + math.sin(animationValue * math.pi * 2 + i) * 1.5;
      canvas.drawCircle(pOffset, radius, particlePaint);
    }

    // Connect close particle nodes with thin lines
    for (int i = 0; i < points.length; i++) {
      for (int j = i + 1; j < points.length; j++) {
        final d = (points[i] - points[j]).distance;
        if (d < 110) {
          canvas.drawLine(points[i], points[j], linePaint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant PulseBackgroundPainter oldDelegate) {
    return oldDelegate.animationValue != animationValue ||
        oldDelegate.isDark != isDark;
  }
}
