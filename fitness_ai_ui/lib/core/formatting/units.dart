import 'dart:ui' show FontFeature;

import 'package:flutter/painting.dart' show TextStyle;

/// The profile's `unit_system`. The backend always stores kilograms and
/// centimetres; this only changes what the user sees and types.
enum UnitSystem {
  metric,
  imperial;

  static UnitSystem parse(String? raw) => raw == 'imperial' ? imperial : metric;

  String get apiValue => name;
}

/// Feet and inches for a height in imperial units.
typedef FeetInches = ({int feet, int inches});

/// Every weight/height conversion and display format in the app goes through here.
class Units {
  const Units(this.system);

  const Units.metric() : system = UnitSystem.metric;

  final UnitSystem system;

  static const double kgPerLb = 0.45359237;
  static const double cmPerInch = 2.54;

  bool get isImperial => system == UnitSystem.imperial;

  /// "kg" or "lb".
  String get weightLabel => isImperial ? 'lb' : 'kg';

  /// One tap on a +/- weight stepper, in kilograms (2.5 kg or 5 lb).
  double get weightStepKg => isImperial ? 5 * kgPerLb : 2.5;

  /// Kilograms to the user's unit.
  double fromKg(double kg) => isImperial ? kg / kgPerLb : kg;

  /// A value typed in the user's unit to kilograms.
  double toKg(double value) => isImperial ? value * kgPerLb : value;

  /// Number shown in an editable weight field: at most one decimal, no trailing ".0".
  String weightInput(double kg) => trimNumber(fromKg(kg), decimals: 1);

  /// "82.5 kg", "185 lb".
  String formatWeight(double kg, {int decimals = 1, bool withUnit = true}) {
    final text = trimNumber(fromKg(kg), decimals: decimals);
    return withUnit ? '$text $weightLabel' : text;
  }

  /// Volume (weight x reps), compacted past 10,000: "9,850 kg", "12.4k lb".
  String formatVolume(double kgReps, {bool withUnit = true}) {
    final value = fromKg(kgReps);
    final String text;
    if (value.abs() >= 10000) {
      text = '${(value / 1000).toStringAsFixed(1)}k';
    } else {
      text = _groupThousands(value.round());
    }
    return withUnit ? '$text $weightLabel' : text;
  }

  /// "178 cm" or "5 ft 10 in".
  String formatHeight(double cm) {
    if (!isImperial) return '${cm.round()} cm';
    final ft = cmToFeetInches(cm);
    return '${ft.feet} ft ${ft.inches} in';
  }

  static FeetInches cmToFeetInches(double cm) {
    final totalInches = (cm / cmPerInch).round();
    return (feet: totalInches ~/ 12, inches: totalInches % 12);
  }

  static double feetInchesToCm(int feet, num inches) => (feet * 12 + inches) * cmPerInch;

  /// Rounds to [decimals] places and drops trailing zeros: 82.50 -> "82.5", 80.0 -> "80".
  static String trimNumber(double value, {int decimals = 1}) {
    var text = value.toStringAsFixed(decimals);
    if (text.contains('.')) {
      text = text.replaceFirst(RegExp(r'0+$'), '');
      if (text.endsWith('.')) text = text.substring(0, text.length - 1);
    }
    return text == '-0' ? '0' : text;
  }

  static String _groupThousands(int value) {
    final digits = value.abs().toString();
    final buffer = StringBuffer(value < 0 ? '-' : '');
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
      buffer.write(digits[i]);
    }
    return buffer.toString();
  }
}

/// Fixed-width digits so weights, reps, timers and scores don't jitter as they change.
const tabularFigures = [FontFeature.tabularFigures()];

/// [style] with tabular figures applied.
TextStyle tabular(TextStyle? style) =>
    (style ?? const TextStyle()).copyWith(fontFeatures: tabularFigures);
