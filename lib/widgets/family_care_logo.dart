import 'dart:math' as math;
import 'package:flutter/material.dart';

class FamilyCareLogo extends StatelessWidget {
  final double size;
  final double pulseValue;

  const FamilyCareLogo({
    super.key,
    this.size = 120.0,
    this.pulseValue = 0.0,
  });

  @override
  Widget build(BuildContext context) {
    final scale = 1.0 + (math.sin(pulseValue * math.pi * 2) * 0.04);

    return Transform.scale(
      scale: scale,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(
            colors: [
              Color(0xFF2563EB),
              Color(0xFF0D9488),
              Color(0xFF1D4ED8),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF2563EB).withValues(alpha: 0.35),
              blurRadius: 28,
              spreadRadius: 2,
            ),
            BoxShadow(
              color: const Color(0xFF0D9488).withValues(alpha: 0.25),
              blurRadius: 40,
              spreadRadius: 6,
            ),
          ],
        ),
        child: Padding(
          padding: EdgeInsets.all(size * 0.05),
          child: Container(
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Color(0xFF0A0F1D),
            ),
            child: Center(
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Outer Medical Shield Ring
                  Icon(
                    Icons.shield_outlined,
                    size: size * 0.58,
                    color: const Color(0xFF60A5FA).withValues(alpha: 0.8),
                  ),

                  // Center Pulsing Family Health Heart
                  Icon(
                    Icons.favorite_rounded,
                    size: size * 0.36,
                    color: const Color(0xFFFF6B6B),
                  ),

                  // Family Hands / Care Cross icon overlay
                  Positioned(
                    top: size * 0.22,
                    child: Icon(
                      Icons.add_rounded,
                      size: size * 0.18,
                      color: Colors.white,
                    ),
                  ),

                  // Small orbiting dot badge
                  Positioned(
                    top: size * 0.16 + (math.sin(pulseValue * math.pi * 2) * 4),
                    right: size * 0.18,
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color(0xFFFFB703),
                        boxShadow: [
                          BoxShadow(
                            color: Color(0xFFFFB703),
                            blurRadius: 8,
                            spreadRadius: 2,
                          )
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
