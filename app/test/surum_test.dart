import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ticari_mobil/main.dart';

/// Ekranda görünen sürüm pubspec.yaml'daki sürümle aynı olmalı (0.10.1'de unutulmuştu).
void main() {
  test('Ekrandaki sürüm pubspec.yaml ile aynı', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final surum = RegExp(r'^version:\s*([0-9.]+)', multiLine: true).firstMatch(pubspec)!.group(1);
    expect(uygulamaSurumu, surum);
  });
}
