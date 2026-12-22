import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lunabot_ddz/app_info.dart';

void main() {
  test('app_info 与 pubspec.yaml 版本一致', () {
    final String pubspec = File('pubspec.yaml').readAsStringSync();
    final RegExpMatch? m = RegExp(
            r'^version:\s*([0-9]+\.[0-9]+\.[0-9]+)\+([0-9]+)\s*$',
            multiLine: true)
        .firstMatch(pubspec);
    expect(m, isNotNull, reason: 'pubspec.yaml 里应有 version: x.y.z+n');
    expect(m!.group(1), kAppVersion);
    expect(m.group(2), kAppBuild);
  });

  test('开发者 GitHub、应用名与版本行', () {
    expect(kAppName, 'Lunabot');
    expect(kAppName.contains('斗地主'), isFalse);
    expect(kDeveloperGithub, 'junhao3353');
    expect(kDeveloperGithubUrl, 'https://github.com/junhao3353');
    expect(kAppVersionLine, '版本 0.3.4（34）');
    expect(kDeveloperLine, '开发者 GitHub：@junhao3353');
  });
}
