import 'package:fitness_ai_ui/core/formatting/units.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const metric = Units.metric();
  const imperial = Units(UnitSystem.imperial);

  test('unit system parses the profile value, defaulting to metric', () {
    expect(UnitSystem.parse('imperial'), UnitSystem.imperial);
    expect(UnitSystem.parse('metric'), UnitSystem.metric);
    expect(UnitSystem.parse(null), UnitSystem.metric);
    expect(UnitSystem.parse('stones'), UnitSystem.metric);
  });

  test('weights format in the profile unit without trailing zeros', () {
    expect(metric.formatWeight(82.5), '82.5 kg');
    expect(metric.formatWeight(80), '80 kg');
    expect(imperial.formatWeight(100), '220.5 lb');
    expect(imperial.formatWeight(100, withUnit: false), '220.5');
  });

  test('a weight typed in pounds round-trips back to the same display value', () {
    for (final lb in [45.0, 135.0, 137.5, 225.0, 315.0]) {
      final kg = imperial.toKg(lb);
      expect(imperial.weightInput(kg), Units.trimNumber(lb));
    }
  });

  test('stepper increments are 2.5 kg or 5 lb', () {
    expect(metric.weightStepKg, 2.5);
    expect(imperial.fromKg(imperial.weightStepKg), closeTo(5, 1e-9));
  });

  test('volume groups thousands and compacts past 10k', () {
    expect(metric.formatVolume(9850), '9,850 kg');
    expect(metric.formatVolume(12400), '12.4k kg');
    expect(metric.formatVolume(0), '0 kg');
    expect(imperial.formatVolume(1000, withUnit: false), '2,205');
  });

  test('height converts to whole feet and inches without an "12 in" overflow', () {
    expect(Units.cmToFeetInches(177.8), (feet: 5, inches: 10));
    expect(Units.cmToFeetInches(182.0), (feet: 6, inches: 0)); // 71.65 in rounds to 72
    expect(imperial.formatHeight(177.8), '5 ft 10 in');
    expect(metric.formatHeight(178.4), '178 cm');
    expect(Units.feetInchesToCm(5, 10), closeTo(177.8, 1e-9));
  });

  test('trimNumber rounds and drops trailing zeros', () {
    expect(Units.trimNumber(82.50), '82.5');
    expect(Units.trimNumber(80.04), '80');
    expect(Units.trimNumber(-0.01), '0');
    expect(Units.trimNumber(1.256, decimals: 2), '1.26');
  });

  test('tabular figures are applied to a style', () {
    expect(tabular(null).fontFeatures, tabularFigures);
  });
}
