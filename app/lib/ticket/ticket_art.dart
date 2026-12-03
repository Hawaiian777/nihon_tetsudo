import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:tetsudo_core/tetsudo_core.dart';

/// Original cartoon artwork for The Ticketed Passenger (§37.1, §37.8).
/// All shapes are drawn in code — inspired by the general look of Japanese
/// trains, not copied from any livery or mascot.

class TicketPalette {
  final Color background, text, accent, accent2, dim;
  final double radius;
  const TicketPalette(this.background, this.text, this.accent, this.accent2, this.dim, {this.radius = 22});

  static TicketPalette of(TicketStyle s, Color neon, Season season) => switch (s) {
        TicketStyle.neon => TicketPalette(Colors.black, Colors.white, neon, const Color(0xFF00FFFF), const Color(0xFF9E9E9E)),
        TicketStyle.traditional => const TicketPalette(
            Color(0xFFF1EBD8), Color(0xFF1B1B1B), Color(0xFF2E7D32), Color(0xFF6D4C41), Color(0xFF6B6B6B), radius: 10),
        TicketStyle.kawaii => const TicketPalette(
            Colors.black, Colors.white, Color(0xFFFF6EC7), Color(0xFFFFF176), Color(0xFFBDBDBD), radius: 30),
        TicketStyle.shinkansen => const TicketPalette(
            Colors.black, Colors.white, Color(0xFF1F51FF), Color(0xFFFFFFFF), Color(0xFF9E9E9E)),
        TicketStyle.sleeper => const TicketPalette(
            Color(0xFF02030A), Color(0xFFEDE7F6), Color(0xFFBC13FE), Color(0xFFFFD54F), Color(0xFF8E89A8)),
        TicketStyle.airport => const TicketPalette(
            Colors.black, Colors.white, Color(0xFF00FFFF), Color(0xFF39FF14), Color(0xFF9E9E9E)),
        TicketStyle.vintage => const TicketPalette(
            Color(0xFFE8D9B5), Color(0xFF3E2723), Color(0xFF8D6E63), Color(0xFFB71C1C), Color(0xFF7B6A58), radius: 8),
        TicketStyle.seasonal => TicketPalette(Colors.black, Colors.white, _seasonAccent(season), neon, const Color(0xFF9E9E9E)),
        TicketStyle.minimalist => const TicketPalette(
            Colors.black, Colors.white, Color(0xFFFFFFFF), Color(0xFFBDBDBD), Color(0xFF8A8A8A), radius: 14),
      };

  static Color _seasonAccent(Season s) => switch (s) {
        Season.spring => const Color(0xFFFFB7D5),
        Season.summer => const Color(0xFF39FF14),
        Season.autumn => const Color(0xFFFF7A1A),
        Season.winter => const Color(0xFFB3E5FC),
      };
}

/// Little animated train character.
class CartoonTrainPainter extends CustomPainter {
  final CartoonTrain kind;
  final Color body;
  final double phase; // 0..1 animation phase
  final bool animate;
  CartoonTrainPainter(this.kind, this.body, this.phase, {this.animate = true});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final bob = animate ? math.sin(phase * math.pi * 2) * h * 0.03 : 0.0;
    canvas.translate(0, bob);
    final p = Paint()..color = body;
    final dark = Paint()..color = Colors.black;
    final white = Paint()..color = Colors.white;

    // Body shape by type.
    final r = RRect.fromLTRBAndCorners(w * 0.05, h * 0.22, w * 0.92, h * 0.78,
        topLeft: Radius.circular(h * 0.18),
        bottomLeft: Radius.circular(h * 0.1),
        topRight: Radius.circular(kind == CartoonTrain.shinkansen || kind == CartoonTrain.airportExpress ? h * 0.5 : h * 0.2),
        bottomRight: Radius.circular(h * 0.12));
    if (kind == CartoonTrain.steam) {
      canvas.drawRRect(RRect.fromLTRBR(w * 0.1, h * 0.35, w * 0.8, h * 0.75, Radius.circular(h * 0.1)), p);
      canvas.drawRect(Rect.fromLTWH(w * 0.62, h * 0.1, w * 0.1, h * 0.28), p); // chimney
      final smoke = Paint()..color = Colors.white.withAlpha(150);
      for (var i = 0; i < 3; i++) {
        final t = (phase + i / 3) % 1;
        canvas.drawCircle(Offset(w * (0.67 - t * 0.3), h * (0.08 - t * 0.05)), h * (0.05 + t * 0.06), smoke);
      }
    } else if (kind == CartoonTrain.tram) {
      canvas.drawRRect(RRect.fromLTRBR(w * 0.12, h * 0.25, w * 0.88, h * 0.78, Radius.circular(h * 0.12)), p);
      canvas.drawLine(Offset(w * 0.5, h * 0.25), Offset(w * 0.4, h * 0.02), Paint()..color = body..strokeWidth = 2);
    } else if (kind == CartoonTrain.monorail) {
      canvas.drawRRect(r, p);
      canvas.drawRect(Rect.fromLTWH(w * 0.1, h * 0.78, w * 0.8, h * 0.08), Paint()..color = body.withAlpha(140));
    } else {
      canvas.drawRRect(r, p);
    }

    // Stripe (livery-neutral).
    if (kind != CartoonTrain.steam && kind != CartoonTrain.tram) {
      canvas.drawRect(Rect.fromLTWH(w * 0.05, h * 0.6, w * 0.87, h * 0.05), dark);
    }
    // Windows.
    final winCount = kind == CartoonTrain.subway || kind == CartoonTrain.commuter ? 4 : 3;
    for (var i = 0; i < winCount; i++) {
      final x = w * (0.14 + i * (0.55 / winCount));
      canvas.drawRRect(RRect.fromLTRBR(x, h * 0.32, x + w * 0.1, h * 0.48, const Radius.circular(3)), dark);
    }
    if (kind == CartoonTrain.sleeper) {
      // Tiny moon on the side for the night train.
      canvas.drawCircle(Offset(w * 0.6, h * 0.4), h * 0.07, Paint()..color = const Color(0xFFFFD54F));
    }
    // Cute face on the cab.
    final eyeY = h * 0.42;
    canvas.drawCircle(Offset(w * 0.78, eyeY), h * 0.045, white);
    canvas.drawCircle(Offset(w * 0.86, eyeY), h * 0.045, white);
    canvas.drawCircle(Offset(w * 0.785, eyeY), h * 0.022, dark);
    canvas.drawCircle(Offset(w * 0.865, eyeY), h * 0.022, dark);
    final smile = Path()
      ..moveTo(w * 0.79, h * 0.51)
      ..quadraticBezierTo(w * 0.825, h * 0.56, w * 0.86, h * 0.51);
    canvas.drawPath(smile, Paint()
      ..color = Colors.black
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6);
    // Blinking headlight.
    final on = !animate || (phase * 4).floor() % 2 == 0;
    canvas.drawCircle(Offset(w * 0.93, h * 0.66), h * 0.04,
        Paint()..color = on ? const Color(0xFFFFF59D) : const Color(0xFF5D5D3A));
    if (on) {
      canvas.drawCircle(Offset(w * 0.96, h * 0.66), h * 0.1, Paint()..color = const Color(0x40FFF59D));
    }
    // Wheels (rotating spokes).
    if (kind != CartoonTrain.monorail) {
      for (final x in [0.22, 0.42, 0.62, 0.8]) {
        final c = Offset(w * x, h * 0.8);
        canvas.drawCircle(c, h * 0.08, dark);
        canvas.drawCircle(c, h * 0.06, Paint()..color = Colors.grey.shade700);
        final a = animate ? phase * math.pi * 2 : 0.0;
        canvas.drawLine(c + Offset(math.cos(a), math.sin(a)) * h * 0.055,
            c - Offset(math.cos(a), math.sin(a)) * h * 0.055, Paint()..color = Colors.white70..strokeWidth = 1.2);
      }
    }
  }

  @override
  bool shouldRepaint(CartoonTrainPainter o) => o.phase != phase || o.body != body || o.kind != kind;
}

/// Miniature railway track progress tracker (§37.4).
class TrackPainter extends CustomPainter {
  final double fraction;
  final List<double> stopFractions; // milestones (0..1)
  final int lastPassed;
  final Color track, accent, dim;
  final bool estimated;
  TrackPainter({
    required this.fraction,
    required this.stopFractions,
    required this.lastPassed,
    required this.track,
    required this.accent,
    required this.dim,
    required this.estimated,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height * 0.62;
    final x0 = 12.0, x1 = size.width - 12;
    final rail = Paint()
      ..color = track
      ..strokeWidth = 2;
    canvas.drawLine(Offset(x0, y - 4), Offset(x1, y - 4), rail);
    canvas.drawLine(Offset(x0, y + 4), Offset(x1, y + 4), rail);
    final sleeper = Paint()
      ..color = track.withAlpha(120)
      ..strokeWidth = 2;
    for (var x = x0; x <= x1; x += 9) {
      canvas.drawLine(Offset(x, y - 7), Offset(x, y + 7), sleeper);
    }
    // Completed portion glow.
    final done = x0 + (x1 - x0) * fraction;
    final glowPaint = Paint()
      ..color = accent
      ..strokeWidth = 3;
    if (estimated) {
      // Dashed when the position is an estimate.
      for (var x = x0; x < done; x += 10) {
        canvas.drawLine(Offset(x, y), Offset(math.min(x + 6, done), y), glowPaint);
      }
    } else {
      canvas.drawLine(Offset(x0, y), Offset(done, y), glowPaint);
    }
    for (var i = 0; i < stopFractions.length; i++) {
      final x = x0 + (x1 - x0) * stopFractions[i];
      final passed = i <= lastPassed;
      canvas.drawCircle(Offset(x, y), i == 0 || i == stopFractions.length - 1 ? 7 : 4.5,
          Paint()..color = passed ? accent : Colors.black);
      canvas.drawCircle(Offset(x, y), i == 0 || i == stopFractions.length - 1 ? 7 : 4.5,
          Paint()
            ..color = passed ? accent : dim
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5);
    }
  }

  @override
  bool shouldRepaint(TrackPainter o) => o.fraction != fraction || o.lastPassed != lastPassed || o.estimated != estimated;
}

/// Perforated separator between ticket sections.
class Perforation extends StatelessWidget {
  final Color color, background;
  const Perforation({super.key, required this.color, required this.background});
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 20,
        child: CustomPaint(painter: _PerfPainter(color, background), size: const Size(double.infinity, 20)),
      );
}

class _PerfPainter extends CustomPainter {
  final Color c, bg;
  _PerfPainter(this.c, this.bg);
  @override
  void paint(Canvas canvas, Size s) {
    final y = s.height / 2;
    final hole = Paint()..color = Colors.black;
    canvas.drawCircle(Offset(0, y), 10, hole);
    canvas.drawCircle(Offset(s.width, y), 10, hole);
    final dot = Paint()..color = c.withAlpha(170);
    for (var x = 16.0; x < s.width - 16; x += 10) {
      canvas.drawCircle(Offset(x, y), 1.8, dot);
    }
  }

  @override
  bool shouldRepaint(_PerfPainter o) => o.c != c;
}

enum Particle { sakura, snow, maple, stars, clouds, none }

Particle particleFor(TicketStyle s, Season season) => switch (s) {
      TicketStyle.kawaii => Particle.sakura,
      TicketStyle.sleeper => Particle.stars,
      TicketStyle.airport => Particle.clouds,
      TicketStyle.seasonal => switch (season) {
          Season.spring => Particle.sakura,
          Season.summer => Particle.clouds,
          Season.autumn => Particle.maple,
          Season.winter => Particle.snow,
        },
      _ => Particle.none,
    };

/// Gentle decorative particles (falling petals, snow, leaves, twinkling stars).
class ParticlePainter extends CustomPainter {
  final Particle kind;
  final double t; // 0..1 looping
  final Color tint;
  ParticlePainter(this.kind, this.t, this.tint);

  @override
  void paint(Canvas canvas, Size size) {
    if (kind == Particle.none) return;
    final rnd = math.Random(7);
    for (var i = 0; i < 14; i++) {
      final sx = rnd.nextDouble(), sp = 0.5 + rnd.nextDouble(), off = rnd.nextDouble();
      final prog = (t * sp + off) % 1;
      final x = (sx + math.sin((prog + i) * math.pi * 2) * 0.03) * size.width;
      final y = prog * size.height;
      switch (kind) {
        case Particle.sakura:
          final p = Paint()..color = const Color(0xCCFFB7D5);
          canvas.save();
          canvas.translate(x, y);
          canvas.rotate(prog * 6);
          canvas.drawOval(const Rect.fromLTWH(-4, -2.5, 8, 5), p);
          canvas.restore();
        case Particle.snow:
          canvas.drawCircle(Offset(x, y), 1.5 + sp, Paint()..color = const Color(0xCCFFFFFF));
        case Particle.maple:
          final p = Paint()..color = const Color(0xCCFF7A1A);
          canvas.save();
          canvas.translate(x, y);
          canvas.rotate(prog * 5);
          final path = Path();
          for (var k = 0; k < 5; k++) {
            final a = k * 2 * math.pi / 5 - math.pi / 2;
            path.lineTo(math.cos(a) * 5, math.sin(a) * 5);
            path.lineTo(math.cos(a + 0.6) * 2, math.sin(a + 0.6) * 2);
          }
          path.close();
          canvas.drawPath(path, p);
          canvas.restore();
        case Particle.stars:
          final tw = (math.sin((t * 6 + i) * math.pi) + 1) / 2;
          canvas.drawCircle(Offset(sx * size.width, off * size.height), 0.8 + tw * 1.2,
              Paint()..color = Colors.white.withAlpha((80 + tw * 150).round()));
        case Particle.clouds:
          final cx = ((t * 0.3 * sp + off) % 1.2 - 0.1) * size.width;
          final cy = off * size.height * 0.4;
          final p = Paint()..color = tint.withAlpha(30);
          canvas.drawCircle(Offset(cx, cy), 8, p);
          canvas.drawCircle(Offset(cx + 9, cy - 3), 10, p);
          canvas.drawCircle(Offset(cx + 19, cy), 7, p);
        case Particle.none:
          break;
      }
    }
  }

  @override
  bool shouldRepaint(ParticlePainter o) => o.t != t || o.kind != kind;
}

/// Original commemorative stamp (circular, 駅スタンプ-inspired but clearly
/// a personal souvenir — never an official stamp design).
class StampPainter extends CustomPainter {
  final String top, middle, bottom;
  final Color color;
  StampPainter(this.top, this.middle, this.bottom, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 2;
    final ring = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    canvas.drawCircle(c, r, ring);
    canvas.drawCircle(c, r - 5, ring..strokeWidth = 1);
    // Small rail icon.
    final rail = Paint()
      ..color = color
      ..strokeWidth = 1.4;
    canvas.drawLine(c + Offset(-r * 0.45, r * 0.18), c + Offset(r * 0.45, r * 0.18), rail);
    canvas.drawLine(c + Offset(-r * 0.45, r * 0.28), c + Offset(r * 0.45, r * 0.28), rail);
    void text(String s, double dy, double fs, {FontWeight w = FontWeight.bold}) {
      final tp = TextPainter(
        text: TextSpan(text: s, style: TextStyle(color: color, fontSize: fs, fontWeight: w)),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: r * 1.6);
      tp.paint(canvas, c + Offset(-tp.width / 2, dy - tp.height / 2));
    }

    text(top, -r * 0.5, r * 0.17, w: FontWeight.w500);
    text(middle, -r * 0.08, r * 0.3);
    text(bottom, r * 0.52, r * 0.16, w: FontWeight.w500);
  }

  @override
  bool shouldRepaint(StampPainter o) => o.middle != middle || o.color != color;
}
