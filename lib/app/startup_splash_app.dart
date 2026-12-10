import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Premium, medical-grade animated splash screen for AndroCare360.
///
/// Features a rotating 3D DNA helix morphing into a protective shield,
/// floating microscopic particles, glowing pulse waves, and medical HUD overlays.
class StartupSplashApp extends StatefulWidget {
  const StartupSplashApp({super.key});

  @override
  State<StartupSplashApp> createState() => _StartupSplashAppState();
}

class _StartupSplashAppState extends State<StartupSplashApp>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  final List<AmbientParticle> _particles = [];

  @override
  void initState() {
    super.initState();

    // 7.5 seconds total duration: 4.1s DNA/shield animation + 3.4s brand image display
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 7500),
    )..forward();

    // Initialize 35 high-fidelity floating particles with varying sizes, speeds and opacities
    final random = math.Random(42); // Seeded for consistency
    for (int i = 0; i < 35; i++) {
      _particles.add(
        AmbientParticle(
          xRatio: random.nextDouble(),
          yRatio: random.nextDouble(),
          radius: random.nextDouble() * 4.0 + 1.5,
          speed: random.nextDouble() * 0.4 + 0.1,
          phase: random.nextDouble() * math.pi * 2,
          opacity: random.nextDouble() * 0.4 + 0.2,
        ),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
    );

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: const Color(0xFF0B1220), // Premium Dark Navy
        body: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            final val = _controller.value;

            // 1. DNA/Shield 3D animation occupies first 4.1s (0.0 to 0.5466 of 7.5s)
            final painterValue = (val / 0.5466).clamp(0.0, 1.0);

            // 2. CustomPaint visual fades out between 4100ms and 4500ms (0.5466 to 0.6)
            double paintOpacity = 1.0;
            if (val > 0.5466) {
              paintOpacity = (1.0 - (val - 0.5466) / 0.0533).clamp(0.0, 1.0);
            }

            // 3. Global fade-out transition at the very end of the sequence (7100ms to 7500ms: 0.9466 to 1.0)
            double globalOpacity = 1.0;
            if (val > 0.9466) {
              globalOpacity = (1.0 - val) / 0.0533;
            }

            return Opacity(
              opacity: globalOpacity.clamp(0.0, 1.0),
              child: Stack(
                children: [
                  // 1. Dark Navy to deep indigo medical gradient background
                  Positioned.fill(
                    child: Container(
                      decoration: const BoxDecoration(
                        gradient: RadialGradient(
                          center: Alignment.center,
                          radius: 1.2,
                          colors: [
                            Color(0xFF101C36), // Light navy center glow
                            Color(0xFF070B14), // Deep navy border
                          ],
                        ),
                      ),
                    ),
                  ),

                  // 2. Interactive animated custom painter drawing all medical-grade visuals
                  Positioned.fill(
                    child: Opacity(
                      opacity: paintOpacity,
                      child: CustomPaint(
                        painter: MedicalSplashPainter(
                          animationValue: painterValue,
                          particles: _particles,
                        ),
                      ),
                    ),
                  ),

                  // 3. Brand splash image — fades in after DNA animation ends (t > 0.6721)
                  _buildSplashImage(val),

                  // 4. Bottom tagline & security badge
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 40.0),
                      child: _buildBottomTagline(val),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildSplashImage(double val) {
    // We want the splash image to fade in AFTER the DNA animation.
    // DNA animation completes at t=0.5466 (4100ms / 7500ms).
    double imageOpacity = 0.0;

    if (val > 0.5466) {
      final t = ((val - 0.5466) / 0.0533).clamp(0.0, 1.0);
      imageOpacity = math.sin(t * math.pi / 2);
    }

    if (imageOpacity == 0.0) return const SizedBox.shrink();

    return Positioned.fill(
      child: Opacity(
        opacity: imageOpacity,
        child: Container(
          color: Colors.white, // Ensure it has a solid background
          child: Center(
            child: Image.asset(
              'assets/icons/spalsh.png',
              fit: BoxFit.contain,
              width: double.infinity,
              height: double.infinity,
            ),
          ),
        ),
      ),
    );
  }

  /// Bottom security badge — fades in alongside the splash image (t > 0.5466)
  Widget _buildBottomTagline(double val) {
    double opacity = 0.0;
    if (val > 0.5466) {
      final t = ((val - 0.5466) / 0.0533).clamp(0.0, 1.0);
      opacity = math.sin(t * math.pi / 2);
    }

    return Opacity(
      opacity: opacity,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFF8AB4F8).withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: const Color(0xFF8AB4F8).withValues(alpha: 0.15),
            width: 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.lock_outline_rounded,
              size: 14,
              color: Color(0xFF8AB4F8),
            ),
            const SizedBox(width: 6),
            Text(
              'تطبيق طبي مشفر بالكامل وآمن',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w500,
                color: const Color(0xFF8AB4F8).withValues(alpha: 0.9),
                fontFamily: 'Outfit',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Helper model for floating background particles
class AmbientParticle {
  final double xRatio;
  final double yRatio;
  final double radius;
  final double speed;
  final double phase;
  final double opacity;

  AmbientParticle({
    required this.xRatio,
    required this.yRatio,
    required this.radius,
    required this.speed,
    required this.phase,
    required this.opacity,
  });
}

/// Custom painter to render all premium visuals, including DNA, Shield Morph, Curves, HUD & EKG
class MedicalSplashPainter extends CustomPainter {
  final double animationValue;
  final List<AmbientParticle> particles;

  MedicalSplashPainter({
    required this.animationValue,
    required this.particles,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.42);

    // 1. Draw smooth vital wave curves in the background
    _drawVitalCurves(canvas, size);

    // 2. Draw floating ambient particles
    _drawParticles(canvas, size);

    // 3. Draw expanding soft pulse waves
    _drawPulseWaves(canvas, center);

    // 4. Draw rotating circular HUD overlay
    _drawMedicalHUD(canvas, center);

    // 5. Draw EKG pulse monitor graph at the bottom area
    _drawEKGLine(canvas, size);

    // 6. Draw Centerpiece (Rotating 3D DNA Helix morphing into a Security Shield)
    _drawCenterpiece(canvas, center);
  }

  void _drawVitalCurves(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    // Subtle blue gradients for the flowing curves
    final colors = [
      const Color(0xFF8AB4F8).withValues(alpha: 0.04),
      const Color(0xFF4285F4).withValues(alpha: 0.02),
    ];

    final double t = animationValue * math.pi * 2;

    for (int i = 0; i < 2; i++) {
      paint.color = colors[i];
      final path = Path();
      
      // Generate fluid waving curves
      final yOffset = size.height * (0.3 + i * 0.2);
      path.moveTo(0, yOffset);
      for (double x = 0; x <= size.width; x += 10) {
        final sinVal = math.sin(x * 0.005 + t + i * math.pi / 2);
        final cosVal = math.cos(x * 0.008 - t * 0.5);
        path.lineTo(x, yOffset + sinVal * 25.0 + cosVal * 15.0);
      }
      canvas.drawPath(path, paint);
    }
  }

  void _drawParticles(Canvas canvas, Size size) {
    final paint = Paint()..style = PaintingStyle.fill;
    final double elapsed = animationValue * 15.0;

    for (final p in particles) {
      // Calculate smooth floating drift using sine/cosine functions based on animation time
      final double dx = math.cos(elapsed * p.speed + p.phase) * 20.0;
      final double dy = math.sin(elapsed * p.speed + p.phase) * 20.0;

      final double px = (p.xRatio * size.width + dx) % size.width;
      final double py = (p.yRatio * size.height + dy) % size.height;

      // Apply soft glow/blur to particles
      paint.color = const Color(0xFF8AB4F8).withValues(alpha: p.opacity);
      canvas.drawCircle(Offset(px, py), p.radius, paint);
    }
  }

  void _drawPulseWaves(Canvas canvas, Offset center) {
    // Initial expansion wave in Phase 1 & 2
    if (animationValue < 0.8) {
      final t = animationValue / 0.8;
      final double radius = t * 220.0;
      final double opacity = (1.0 - t) * 0.12;

      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = const Color(0xFF8AB4F8).withValues(alpha: opacity);

      canvas.drawCircle(center, radius, paint);
      canvas.drawCircle(center, radius * 0.7, paint..strokeWidth = 0.8);
    }

    // Secondary expansion wave triggered during morph completion (Phase 3)
    if (animationValue > 0.5 && animationValue < 0.95) {
      final t = (animationValue - 0.5) / 0.45;
      final double radius = 80.0 + t * 180.0;
      final double opacity = (1.0 - t) * 0.15;

      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..color = const Color(0xFF8AB4F8).withValues(alpha: opacity);

      canvas.drawCircle(center, radius, paint);
    }
  }

  void _drawMedicalHUD(Canvas canvas, Offset center) {
    // HUD fades in starting from t = 0.6 and stays until final fadeout
    if (animationValue < 0.6) return;

    final double t = ((animationValue - 0.6) / 0.3).clamp(0.0, 1.0);
    final double opacity = t * 0.15;

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = const Color(0xFF8AB4F8).withValues(alpha: opacity);

    // Rotating outer dotted ring
    final double rotationAngle = animationValue * math.pi * 0.6;
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(rotationAngle);

    final double radius = 120.0;
    const int dashCount = 36;
    const double angleStep = (math.pi * 2) / dashCount;

    for (int i = 0; i < dashCount; i++) {
      if (i % 2 == 0) {
        final startAngle = i * angleStep;
        canvas.drawArc(
          Rect.fromCircle(center: Offset.zero, radius: radius),
          startAngle,
          angleStep,
          false,
          paint,
        );
      }
    }
    
    // Tiny medical HUD crosshairs / ticks
    canvas.drawLine(const Offset(-130, 0), const Offset(-125, 0), paint);
    canvas.drawLine(const Offset(125, 0), const Offset(130, 0), paint);
    canvas.drawLine(const Offset(0, -130), const Offset(0, -125), paint);
    canvas.drawLine(const Offset(0, 125), const Offset(0, 130), paint);

    canvas.restore();
  }

  void _drawEKGLine(Canvas canvas, Size size) {
    // EKG line fades in smoothly from t=0.3
    if (animationValue < 0.3) return;

    final double tVal = ((animationValue - 0.3) / 0.6).clamp(0.0, 1.0);
    final double opacity = tVal * 0.06;

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = const Color(0xFF8AB4F8).withValues(alpha: opacity);

    final path = Path();
    final yCenter = size.height * 0.78;
    
    path.moveTo(0, yCenter);

    // EKG function generator
    double getEkgY(double x) {
      final double relativeX = (x - animationValue * 120.0) % 150.0;
      if (relativeX < 80) return 0.0;
      if (relativeX < 85) return -8.0;   // P
      if (relativeX < 90) return 0.0;
      if (relativeX < 93) return 10.0;   // Q
      if (relativeX < 98) return -45.0;  // R peak
      if (relativeX < 103) return 22.0;  // S
      if (relativeX < 109) return -5.0;  // T
      if (relativeX < 115) return 0.0;
      return 0.0;
    }

    for (double x = 0; x <= size.width; x += 3) {
      path.lineTo(x, yCenter + getEkgY(x));
    }

    canvas.drawPath(path, paint);
  }

  void _drawCenterpiece(Canvas canvas, Offset center) {
    // Animation Phase Boundaries
    // 0.0 -> 0.2 : Setup & Fade In
    // 0.2 -> 0.5 : Pure DNA Rotation
    // 0.5 -> 0.75 : Morph DNA to Shield
    // 0.75 -> 1.0 : Full Shield & Glow

    final double val = animationValue;

    // Morph Parameter (0.0 = DNA, 1.0 = Shield)
    double morph = 0.0;
    if (val > 0.50) {
      morph = ((val - 0.50) / 0.25).clamp(0.0, 1.0);
      // Ease in out morph
      morph = math.sin(morph * math.pi / 2);
    }

    // Rotational angles for DNA Helix
    final double rotationY = val * math.pi * 3.5; // Smooth 3D spin

    const int numNodes = 16;
    final List<Offset> pointsA = [];
    final List<Offset> pointsB = [];
    final List<double> depthsA = [];
    final List<double> depthsB = [];

    final double helixHeight = 160.0;
    final double helixRadius = 45.0;

    // 1. Calculate 3D projected coordinates for DNA
    for (int i = 0; i < numNodes; i++) {
      // Linear layout along vertical axis
      final double y = -helixHeight / 2 + (i * (helixHeight / (numNodes - 1)));
      
      // Spiral phase offset
      final double phase = i * 0.42;

      // Coordinate for Strand A on a vertical cylinder
      final double angleA = rotationY + phase;
      final double xA = helixRadius * math.cos(angleA);
      final double zA = helixRadius * math.sin(angleA);

      // Coordinate for Strand B (opposite side of cylinder)
      final double angleB = rotationY + phase + math.pi;
      final double xB = helixRadius * math.cos(angleB);
      final double zB = helixRadius * math.sin(angleB);

      pointsA.add(Offset(xA, y));
      pointsB.add(Offset(xB, y));
      
      // Depths (-1.0 to 1.0) for depth scaling
      depthsA.add(zA / helixRadius);
      depthsB.add(zB / helixRadius);
    }

    // 2. Generate Shield outline target points (32 points total)
    final List<Offset> shieldPoints = [];
    for (int j = 0; j < numNodes * 2; j++) {
      shieldPoints.add(_getShieldOutlinePoint(j / (numNodes * 2.0), 65.0));
    }

    // 3. Perform Lerp morphing between DNA points & Shield outline points
    final List<Offset> morphedPoints = [];
    final List<double> morphedDepths = [];

    for (int i = 0; i < numNodes; i++) {
      // Map Strand A to first half of shield
      final Offset dnaA = pointsA[i];
      final Offset targetA = shieldPoints[i];
      final double depthA = depthsA[i];
      
      morphedPoints.add(Offset(
        dnaA.dx + (targetA.dx - dnaA.dx) * morph,
        dnaA.dy + (targetA.dy - dnaA.dy) * morph,
      ));
      morphedDepths.add(depthA + (1.0 - depthA) * morph); // Flatten depth to 1.0 as shield forms
    }

    for (int i = 0; i < numNodes; i++) {
      // Map Strand B to second half of shield (reversed to make loop sequential)
      final Offset dnaB = pointsB[i];
      final Offset targetB = shieldPoints[numNodes * 2 - 1 - i];
      final double depthB = depthsB[i];

      morphedPoints.add(Offset(
        dnaB.dx + (targetB.dx - dnaB.dx) * morph,
        dnaB.dy + (targetB.dy - dnaB.dy) * morph,
      ));
      morphedDepths.add(depthB + (1.0 - depthB) * morph);
    }

    // 4. Draw morphed glassmorphism background shield fill
    if (morph > 0.05) {
      final path = Path();
      path.moveTo(center.dx + morphedPoints[0].dx, center.dy + morphedPoints[0].dy);
      for (int k = 1; k < morphedPoints.length; k++) {
        path.lineTo(center.dx + morphedPoints[k].dx, center.dy + morphedPoints[k].dy);
      }
      path.close();

      // Semi-transparent blue glassmorphism shield fill
      final fillPaint = Paint()
        ..style = PaintingStyle.fill
        ..color = const Color(0xFF8AB4F8).withValues(alpha: morph * 0.08);
      canvas.drawPath(path, fillPaint);

      // Radial neon glow behind the forming shield
      final glowPaint = Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFF4285F4).withValues(alpha: morph * 0.15),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCircle(center: center, radius: 80))
        ..style = PaintingStyle.fill;
      canvas.drawCircle(center, 80, glowPaint);
    }

    // 5. Draw DNA Rungs (connecting rungs between opposite helix nodes)
    if (morph < 0.95) {
      final double rungOpacity = (1.0 - morph) * 0.35;
      final rungPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round;

      for (int i = 0; i < numNodes; i++) {
        final nodeA = center + morphedPoints[i];
        final nodeB = center + morphedPoints[numNodes * 2 - 1 - i];

        // Depth-based gradient color for rungs
        final double depth = (morphedDepths[i] + morphedDepths[numNodes * 2 - 1 - i]) / 2.0;
        final double brightness = (depth + 1.0) / 2.0; // 0.0 to 1.0

        rungPaint.color = Color.lerp(
          const Color(0xFF1967D2), // Darker blue back
          const Color(0xFF8AB4F8), // Lighter blue front
          brightness,
        )!.withValues(alpha: rungOpacity);

        canvas.drawLine(nodeA, nodeB, rungPaint);
      }
    }

    // 6. Draw Helix strands (connecting nodes along Strand A & Strand B)
    if (morph < 0.95) {
      final double strandOpacity = (1.0 - morph) * 0.6;
      final strandPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round;

      // Strand A
      for (int i = 0; i < numNodes - 1; i++) {
        final pt1 = center + morphedPoints[i];
        final pt2 = center + morphedPoints[i + 1];
        final double brightness = (morphedDepths[i] + 1.0) / 2.0;
        strandPaint.color = Color.lerp(
          const Color(0xFF1967D2),
          const Color(0xFF8AB4F8),
          brightness,
        )!.withValues(alpha: strandOpacity);
        canvas.drawLine(pt1, pt2, strandPaint);
      }

      // Strand B
      for (int i = 0; i < numNodes - 1; i++) {
        final pt1 = center + morphedPoints[numNodes * 2 - 1 - i];
        final pt2 = center + morphedPoints[numNodes * 2 - 2 - i];
        final double brightness = (morphedDepths[numNodes * 2 - 1 - i] + 1.0) / 2.0;
        strandPaint.color = Color.lerp(
          const Color(0xFF1967D2),
          const Color(0xFF8AB4F8),
          brightness,
        )!.withValues(alpha: strandOpacity);
        canvas.drawLine(pt1, pt2, strandPaint);
      }
    }

    // 7. Draw Shield outline border
    if (morph > 0.05) {
      final double borderOpacity = morph * 0.8;
      final borderPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.8
        ..strokeCap = StrokeCap.round
        ..shader = const LinearGradient(
          colors: [
            Color(0xFF8AB4F8), // Ice blue
            Color(0xFF4285F4), // Medical blue
          ],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ).createShader(Rect.fromCircle(center: center, radius: 70));

      final path = Path();
      path.moveTo(center.dx + morphedPoints[0].dx, center.dy + morphedPoints[0].dy);
      for (int k = 1; k < morphedPoints.length; k++) {
        path.lineTo(center.dx + morphedPoints[k].dx, center.dy + morphedPoints[k].dy);
      }
      path.close();

      canvas.drawPath(
        path,
        borderPaint..color = borderPaint.color.withValues(alpha: borderOpacity),
      );
    }

    // 8. Draw individual DNA/Shield glowing vertex nodes
    final double nodeOpacity = (1.0 - morph) * 0.8 + morph * 0.95;
    final nodePaint = Paint()..style = PaintingStyle.fill;

    for (int k = 0; k < morphedPoints.length; k++) {
      final nodePos = center + morphedPoints[k];
      final double brightness = (morphedDepths[k] + 1.0) / 2.0; // 3D depth scaling

      // Front nodes are larger and glow brighter cyan; back nodes are smaller and dimmer blue
      final double nodeSize = (1.8 + brightness * 2.8) * (1.0 - morph * 0.2);
      
      nodePaint.color = Color.lerp(
        const Color(0xFF1A5F7A), // Deep teal back
        const Color(0xFF8AB4F8), // Bright cyan front
        brightness,
      )!.withValues(alpha: nodeOpacity);

      canvas.drawCircle(nodePos, nodeSize, nodePaint);

      // Extra white core glow for front nodes in Phase 4
      if (brightness > 0.8 && val > 0.4) {
        canvas.drawCircle(
          nodePos,
          nodeSize * 0.4,
          Paint()..color = Colors.white.withValues(alpha: nodeOpacity),
        );
      }
    }
  }

  /// Parametric representation of the shield outline geometry
  Offset _getShieldOutlinePoint(double u, double size) {
    double x = 0;
    double y = 0;

    // Symmetric bezier-like shape
    if (u <= 0.25) {
      // Top left corner edge
      final t = u / 0.25;
      x = -t * size;
      y = -size * 0.8 + (1.0 - t) * (size * 0.1) - (t * size * 0.15);
    } else if (u <= 0.5) {
      // Left curve flowing down to the bottom tip
      final t = (u - 0.25) / 0.25;
      x = -size + (t * size);
      y = -size * 0.95 + (t * size * 2.25) - (1.0 - t) * t * (size * 0.3);
    } else if (u <= 0.75) {
      // Right curve flowing up from the bottom tip
      final t = (u - 0.5) / 0.25;
      x = t * size;
      y = size * 1.3 - (t * size * 2.25) + (1.0 - t) * t * (size * 0.3);
    } else {
      // Top right corner edge
      final t = (u - 0.75) / 0.25;
      x = size - (t * size);
      y = -size * 0.95 + t * (size * 0.15) + (1.0 - t) * (size * 0.1);
    }

    return Offset(x, y);
  }

  @override
  bool shouldRepaint(covariant MedicalSplashPainter oldDelegate) {
    return oldDelegate.animationValue != animationValue;
  }
}
