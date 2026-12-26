import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The figure shown while a clip is checked. Lifts people check most have their
/// own; everything else gets [scan], which suggests no exercise.
enum FormAnimation {
  squat,
  deadlift,
  benchPress,
  bicepsCurl,
  tricepsPushdown,
  scan;

  /// Matches only when every word is known, so a variation that looks different
  /// (Front Squat, Leg Curl, Incline Bench Press) falls back to [scan].
  static FormAnimation forExercise(String name) {
    final words = name
        .toLowerCase()
        .replaceAll(RegExp(r'push[\s-]*down|press[\s-]*down'), 'pushdown')
        .replaceAll(RegExp(r'dead[\s-]+lift'), 'deadlift')
        .split(RegExp('[^a-z0-9]+'))
        .where((word) => word.isNotEmpty)
        .map((word) => word.endsWith('s') && !word.endsWith('ss') ? word.substring(0, word.length - 1) : word)
        .toSet();
    bool matches(Set<String> required, Set<String> optional) =>
        words.containsAll(required) && words.difference(required).difference(optional).isEmpty;

    if (matches({'squat'}, {'barbell', 'back', 'high', 'low', 'bar'})) return squat;
    if (matches({'deadlift'}, {'barbell', 'conventional'})) return deadlift;
    if (matches({'bench', 'press'}, {'barbell', 'dumbbell', 'flat', 'chest'})) return benchPress;
    if (matches({'curl'}, {'bicep', 'barbell', 'dumbbell', 'ez', 'bar', 'standing'})) return bicepsCurl;
    if (matches({'pushdown'}, {'tricep', 'cable', 'rope', 'bar', 'straight', 'v'})) return tricepsPushdown;
    return scan;
  }

  CustomPainter painter(Animation<double> time, ThemeData theme) {
    final colors = theme.colorScheme;
    if (this == scan) {
      return _ScanPainter(time, body: colors.onSurface, accent: colors.primary, frame: colors.outline);
    }
    return _LiftPainter(
      time,
      this,
      body: colors.onSurface,
      accent: colors.primary,
      frame: colors.outline,
      surface: theme.cardTheme.color ?? colors.surface,
    );
  }
}

void _drawViewfinder(Canvas canvas, Color color) {
  final line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = 2.5
    ..color = color;
  for (final (x, y, dx, dy) in [(4.0, 4.0, 1, 1), (96.0, 4.0, -1, 1), (4.0, 96.0, 1, -1), (96.0, 96.0, -1, -1)]) {
    canvas.drawPath(
      Path()..addPolygon([Offset(x + 12 * dx, y), Offset(x, y), Offset(x, y + 12 * dy)], false),
      line,
    );
  }
}

/// One moment of a lift, seen from the side.
class _Pose {
  const _Pose({
    required this.head,
    required this.shoulder,
    required this.elbow,
    required this.hand,
    required this.hip,
    required this.knee,
    required this.ankle,
  });

  final Offset head, shoulder, elbow, hand, hip, knee, ankle;
}

/// A side-view figure doing one lift. Limb lengths never change; joints between two
/// known points are solved, so the movement stays believable. Drawn on a 100 x 100 grid.
class _LiftPainter extends CustomPainter {
  _LiftPainter(
    this.time,
    this.lift, {
    required this.body,
    required this.accent,
    required this.frame,
    required this.surface,
  }) : super(repaint: time);

  final Animation<double> time;
  final FormAnimation lift;
  final Color body;
  final Color accent;
  final Color frame;
  final Color surface;

  static const _floor = 91.0;
  static const _shin = 19.0;
  static const _thigh = 19.0;
  static const _torso = 26.0;
  static const _upperArm = 14.0;
  static const _forearm = 13.0;
  static const _pulley = Offset(62, 11);

  /// The joint between [from] and [to]; [side] picks which way it bends.
  static Offset _joint(Offset from, Offset to, double first, double second, int side) {
    final between = to - from;
    final distance = between.distance.clamp((first - second).abs() + 0.01, first + second);
    final direction = between / between.distance;
    final along = (first * first - second * second + distance * distance) / (2 * distance);
    final out = math.sqrt(math.max(0, first * first - along * along));
    return from + direction * along + Offset(-direction.dy, direction.dx) * (out * side);
  }

  /// [length] away from [from], turned [degrees] forward from hanging straight down.
  static Offset _swing(Offset from, double length, double degrees) {
    final angle = degrees * math.pi / 180;
    return from + Offset(math.sin(angle), math.cos(angle)) * length;
  }

  static Offset _headAbove(Offset shoulder, Offset hip) {
    final up = (shoulder - hip) / (shoulder - hip).distance + const Offset(0.1, -0.5);
    return shoulder + up / up.distance * 12;
  }

  /// [effort] runs from 0 (start of the rep) to 1 (end of the working range).
  _Pose _pose(double effort) {
    switch (lift) {
      case FormAnimation.squat:
        const ankle = Offset(47, 87);
        final hip = Offset.lerp(const Offset(46, 49.5), const Offset(33.5, 71), effort)!;
        // The bar stays over the middle of the foot.
        final reach = 49.5 - hip.dx;
        final shoulder = hip + Offset(reach, -math.sqrt(_torso * _torso - reach * reach));
        return _Pose(
          head: _headAbove(shoulder, hip),
          shoulder: shoulder,
          elbow: _swing(shoulder, _upperArm, -25 - 15 * effort),
          hand: shoulder + const Offset(-2, 1),
          hip: hip,
          knee: _joint(ankle, hip, _shin, _thigh, 1),
          ankle: ankle,
        );
      case FormAnimation.deadlift:
        const ankle = Offset(44, 87);
        final hand = Offset(52, 80 - 28 * effort);
        // Hips rise first, then drive forward.
        final hip = Offset(30 + 13.5 * effort * effort, 60 - 10.5 * effort);
        final shoulder = _joint(hip, hand, _torso, _upperArm + _forearm, -1);
        return _Pose(
          head: _headAbove(shoulder, hip),
          shoulder: shoulder,
          elbow: Offset.lerp(shoulder, hand, _upperArm / (_upperArm + _forearm))!,
          hand: hand,
          hip: hip,
          knee: _joint(ankle, hip, _shin, _thigh, 1),
          ankle: ankle,
        );
      case FormAnimation.benchPress:
        const shoulder = Offset(35, 58);
        final hand = Offset.lerp(const Offset(37, 31.5), const Offset(43, 51), effort)!;
        return _Pose(
          head: const Offset(22.5, 57),
          shoulder: shoulder,
          elbow: _joint(shoulder, hand, _upperArm, _forearm, 1),
          hand: hand,
          hip: const Offset(61, 59),
          knee: const Offset(78, 67.5),
          ankle: const Offset(80, 86.5),
        );
      case FormAnimation.bicepsCurl:
        const shoulder = Offset(47, 26);
        final elbow = _swing(shoulder, _upperArm, 2 + 8 * effort);
        return _Pose(
          head: const Offset(48, 14),
          shoulder: shoulder,
          elbow: elbow,
          hand: _swing(elbow, _forearm, 14 + 124 * effort),
          hip: const Offset(46, 51),
          knee: const Offset(48, 69),
          ankle: const Offset(46, 87),
        );
      case FormAnimation.tricepsPushdown:
        const shoulder = Offset(41, 27);
        final elbow = _swing(shoulder, _upperArm, 8 - 4 * effort);
        return _Pose(
          head: const Offset(44, 15),
          shoulder: shoulder,
          elbow: elbow,
          hand: _swing(elbow, _forearm, 112 - 98 * effort),
          hip: const Offset(35, 51.5),
          knee: const Offset(38.5, 69.5),
          ankle: const Offset(36, 87),
        );
      case FormAnimation.scan:
        throw StateError('scan is drawn by _ScanPainter');
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    // Up and down with a short hold at each end.
    final phase = time.value < 0.5 ? time.value * 2 : 2 - time.value * 2;
    final effort = Curves.easeInOutCubic.transform(((phase - 0.06) / 0.88).clamp(0.0, 1.0));
    final pose = _pose(effort);

    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    void limb(List<Offset> points, Color color, double width) => canvas.drawPath(
      Path()..addPolygon(points, false),
      line
        ..color = color
        ..strokeWidth = width,
    );

    _drawViewfinder(canvas, frame);
    limb(const [Offset(16, _floor), Offset(84, _floor)], frame, 1.5);
    _drawEquipment(canvas, limb, pose, effort);

    // The path the weight should follow.
    limb([for (var i = 0; i <= 16; i++) _pose(i / 16).hand], accent.withValues(alpha: 0.35), 1.4);

    canvas.drawCircle(pose.head, 6.5, Paint()..color = body);
    limb([pose.ankle, pose.ankle + const Offset(8, 1.5)], body, 4);
    limb([pose.shoulder, pose.hip, pose.knee, pose.ankle], body, 5);
    // The arm crosses the body, so an edge keeps it readable.
    final arm = [pose.shoulder, pose.elbow, pose.hand];
    limb(arm, surface, 7.5);
    limb(arm, body, 4.5);

    final working = switch (lift) {
      FormAnimation.squat => [pose.hip, pose.knee],
      FormAnimation.deadlift => [pose.hip],
      FormAnimation.benchPress => [pose.shoulder, pose.elbow],
      _ => [pose.elbow],
    };
    for (final joint in working) {
      canvas.drawCircle(joint, 4 + 5 * effort, Paint()..color = accent.withValues(alpha: 0.35 * effort));
    }
    for (final joint in [pose.shoulder, pose.elbow, pose.hip, pose.knee, pose.ankle]) {
      canvas.drawCircle(joint, working.contains(joint) ? 3 + effort : 2.6, Paint()..color = accent);
    }
    canvas.drawCircle(pose.hand, 2.4, Paint()..color = accent);
  }

  void _drawEquipment(
    Canvas canvas,
    void Function(List<Offset> points, Color color, double width) limb,
    _Pose pose,
    double effort,
  ) {
    void plate(double radius) {
      canvas.drawCircle(pose.hand, radius, Paint()..color = Color.lerp(surface, frame, 0.7)!);
      canvas.drawCircle(
        pose.hand,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = accent,
      );
    }

    switch (lift) {
      case FormAnimation.squat || FormAnimation.deadlift:
        plate(11);
      case FormAnimation.benchPress:
        limb(const [Offset(24, 67), Offset(24, _floor)], frame, 3);
        limb(const [Offset(58, 67), Offset(58, _floor)], frame, 3);
        limb(const [Offset(16, 65.5), Offset(64, 65.5)], frame, 5);
        plate(11);
      case FormAnimation.bicepsCurl:
        plate(7);
      case FormAnimation.tricepsPushdown:
        limb(const [_pulley, Offset(80, 11), Offset(80, _floor)], frame, 3);
        // The stack rises as the handle goes down.
        final top = 72 - (_pose(effort).hand - _pulley).distance + (_pose(0).hand - _pulley).distance;
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(73, top, 14, 15), const Radius.circular(2)),
          Paint()..color = Color.lerp(surface, frame, 0.7)!,
        );
        for (var y = top + 5; y < top + 15; y += 5) {
          limb([Offset(74, y), Offset(86, y)], surface, 1);
        }
        limb([_pulley, pose.hand], accent, 1.2);
        canvas.drawCircle(_pulley, 3.5, Paint()..color = accent);
      case FormAnimation.scan:
        break;
    }
  }

  @override
  bool shouldRepaint(_LiftPainter old) =>
      old.lift != lift || old.body != body || old.accent != accent || old.frame != frame || old.surface != surface;
}

/// A standing figure in a viewfinder, scanned from head to foot and back. It holds
/// no equipment and does no movement, so it fits every exercise. Drawn on a
/// 100 x 100 grid.
class _ScanPainter extends CustomPainter {
  _ScanPainter(this.time, {required this.body, required this.accent, required this.frame}) : super(repaint: time);

  final Animation<double> time;
  final Color body;
  final Color accent;
  final Color frame;

  static const _head = Offset(50, 17);
  static const _neck = Offset(50, 28);
  static const _pelvis = Offset(50, 54);
  // Right-hand side; the left is its mirror image.
  static const _arm = [Offset(60, 31), Offset(67, 43), Offset(71, 55)];
  static const _leg = [Offset(56, 55), Offset(59, 72), Offset(61, 89)];

  static Offset _mirror(Offset point) => Offset(100 - point.dx, point.dy);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    final phase = time.value < 0.5 ? time.value * 2 : 2 - time.value * 2;
    final scanY = 8 + 84 * Curves.easeInOut.transform(phase);

    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = body
      ..strokeWidth = 5;
    _drawViewfinder(canvas, frame);

    canvas.drawCircle(_head, 6.5, Paint()..color = body);
    canvas.drawLine(_neck, _pelvis, line);
    for (final limb in [
      [_neck, ..._arm],
      [_pelvis, ..._leg],
    ]) {
      canvas.drawPath(Path()..addPolygon(limb, false), line);
      canvas.drawPath(Path()..addPolygon([for (final point in limb) _mirror(point)], false), line);
    }

    // Joints light up as the scan passes them.
    for (final joint in [..._arm, ..._leg]) {
      final near = (1 - (joint.dy - scanY).abs() / 16).clamp(0.0, 1.0);
      for (final point in [joint, _mirror(joint)]) {
        canvas.drawCircle(point, 4 + 5 * near, Paint()..color = accent.withValues(alpha: 0.3 * near));
        canvas.drawCircle(point, 3 + near, Paint()..color = accent);
      }
    }

    final glow = Rect.fromLTWH(12, scanY - 8, 76, 16);
    canvas.drawRect(
      glow,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [accent.withValues(alpha: 0), accent.withValues(alpha: 0.35), accent.withValues(alpha: 0)],
        ).createShader(glow),
    );
    canvas.drawLine(
      Offset(12, scanY),
      Offset(88, scanY),
      line
        ..color = accent
        ..strokeWidth = 1.2,
    );
  }

  @override
  bool shouldRepaint(_ScanPainter old) => old.body != body || old.accent != accent || old.frame != frame;
}
