import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:connected_notebook/features/legal/services/terms_service.dart';

/// Guards the release identity across every file that ships it: `pubspec.yaml`
/// is the single source of truth, and the installer, the Windows metadata and
/// the Android package must not drift back to template values.
void main() {
  String read(String path) => File(path).readAsStringSync();

  test('pubspec version is the single source of truth', () {
    final pubspec = read('pubspec.yaml');
    final match =
        RegExp(r'^version:\s*(\d+\.\d+\.\d+)', multiLine: true).firstMatch(pubspec);

    expect(match, isNotNull, reason: 'pubspec.yaml must declare a version');
    final version = match!.group(1);

    // The in-app terms constant is what the acceptance screen records.
    expect(version, TermsService.currentVersion);
  });

  test('installer fallback version matches pubspec', () {
    final iss = read('installer/gumus_not_setup.iss');
    final match =
        RegExp(r'#define MyAppVersion "([^"]+)"').firstMatch(iss);

    expect(match, isNotNull);
    expect(match!.group(1), TermsService.currentVersion);
    // The workflow injects the version via /DMyAppVersion.
    expect(iss, contains('#ifndef MyAppVersion'));
  });

  test('installer packages the real build output and the renamed executable',
      () {
    final iss = read('installer/gumus_not_setup.iss');

    expect(iss, contains(r'..\build\windows\x64\runner\Release\*'));
    expect(iss, contains('#define MyAppExeName "GumusNot.exe"'));
    expect(iss, isNot(contains('connected_notebook')));
  });

  test('Windows runner metadata carries the product identity', () {
    final rc = read('windows/runner/Runner.rc');
    final mainCpp = read('windows/runner/main.cpp');

    expect(rc, isNot(contains('com.example')));
    expect(rc, contains('"ProductName", "GumusNot"'));
    expect(mainCpp, isNot(contains('connected_notebook')));
  });

  test('Android package is not the template placeholder', () {
    final gradle = read('android/app/build.gradle.kts');

    expect(gradle, isNot(contains('com.example')));
    expect(gradle, contains('applicationId = "com.ufukkartal.gumusnot"'));
    // Release builds must be able to pick up a real keystore.
    expect(gradle, contains('key.properties'));
    expect(gradle, contains('signingConfigs'));
  });
}
