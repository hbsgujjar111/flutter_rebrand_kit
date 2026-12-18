// Fixture-based tests for flutter_rebrand_kit 1.4.0.
//
// Every test builds a tiny Flutter-like project inside a temporary directory,
// switches the working directory to it (the tool works on paths relative to
// the project root) and asserts on the files the tool produced.
//
// Run with:  flutter test        (or: dart test, if `test` is a dev dependency)
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_rebrand_kit/src/config/config.dart';
import 'package:flutter_rebrand_kit/src/image_service.dart';
import 'package:flutter_rebrand_kit/src/metadata_service.dart';
import 'package:flutter_rebrand_kit/src/splash/splash_service.dart';
import 'package:flutter_rebrand_kit/src/utils/dark_logo.dart';
import 'package:flutter_rebrand_kit/src/utils/escapers.dart';
import 'package:flutter_rebrand_kit/src/utils/image_utils.dart';
import 'package:flutter_rebrand_kit/src/utils/validators.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

late Directory _originalDirectory;
late Directory _project;

// -----------------------------------------------------------------------------
// Helpers
// -----------------------------------------------------------------------------

void write(String path, String content) {
  final file = File(path);
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(content);
}

String read(String path) => File(path).readAsStringSync();

bool fileExists(String path) => File(path).existsSync();

bool dirExists(String path) => Directory(path).existsSync();

Map<String, String> snapshot(String directory) {
  final result = <String, String>{};
  final root = Directory(directory);
  if (!root.existsSync()) return result;
  for (final entity in root.listSync(recursive: true)) {
    if (entity is File) result[entity.path] = entity.readAsStringSync();
  }
  return result;
}

img.Image decode(String path) {
  final image = img.decodePng(File(path).readAsBytesSync());
  expect(image, isNotNull, reason: '$path should be a valid PNG');
  return image!;
}

/// Writes a transparent PNG with a red disc to `logo.png`.
void writeLogo({int width = 256, int height = 256}) {
  final image = img.Image(width: width, height: height, numChannels: 4);
  final radius = math.min(width, height) / 3;
  for (int y = 0; y < height; y++) {
    for (int x = 0; x < width; x++) {
      final dx = x - width / 2;
      final dy = y - height / 2;
      if (math.sqrt(dx * dx + dy * dy) < radius) {
        image.setPixelRgba(x, y, 220, 20, 60, 255);
      }
    }
  }
  File('logo.png').writeAsBytesSync(img.encodePng(image));
}

/// Writes a transparent PNG with a disc of the given color to `logo.png`.
void writeDiscLogo(int r, int g, int b) {
  final image = img.Image(width: 256, height: 256, numChannels: 4);
  for (int y = 0; y < 256; y++) {
    for (int x = 0; x < 256; x++) {
      final dx = x - 128;
      final dy = y - 128;
      if (math.sqrt(dx * dx + dy * dy) < 85) {
        image.setPixelRgba(x, y, r, g, b, 255);
      }
    }
  }
  File('logo.png').writeAsBytesSync(img.encodePng(image));
}

/// Writes a PNG with a solid block inset by 20% on a transparent canvas.
void writeBlock(String path, {int width = 200, int height = 100}) {
  final image = img.Image(width: width, height: height, numChannels: 4);
  final insetX = (width * 0.2).round();
  final insetY = (height * 0.2).round();
  for (int y = insetY; y < height - insetY; y++) {
    for (int x = insetX; x < width - insetX; x++) {
      image.setPixelRgba(x, y, 30, 144, 255, 255);
    }
  }
  File(path).writeAsBytesSync(img.encodePng(image));
}

/// Writes a fully opaque PNG (no transparency) to `opaque.png`.
void writeOpaqueLogo() {
  final image = img.Image(width: 128, height: 128);
  img.fill(image, color: img.ColorRgb8(10, 120, 200));
  File('opaque.png').writeAsBytesSync(img.encodePng(image));
}

// -----------------------------------------------------------------------------
// Fixtures
// -----------------------------------------------------------------------------

const String _manifest = r'''
<manifest xmlns:android="http://schemas.android.com/apk/res/android"
    package="com.example.app">
    <application
        android:label="app"
        android:name="io.flutter.app.FlutterApplication"
        android:icon="@mipmap/ic_launcher">
        <activity android:name=".MainActivity" android:label="Main Screen" />
    </application>
</manifest>
''';

void androidProject({String package = 'com.example.app'}) {
  write('android/app/src/main/AndroidManifest.xml', _manifest);
  final packagePath = package.replaceAll('.', '/');
  write(
    'android/app/src/main/kotlin/$packagePath/MainActivity.kt',
    'package $package\n\n'
        'import $package.utils.Helper\n'
        'import io.flutter.embedding.android.FlutterActivity\n\n'
        'class MainActivity : FlutterActivity()\n',
  );
  write(
    'android/app/src/main/kotlin/$packagePath/utils/Helper.kt',
    'package $package.utils\n\nclass Helper\n',
  );
  write(
    'android/app/src/main/kotlin/org/other/Other.kt',
    'package org.other\n\nclass Other\n',
  );
  write(
    'android/app/src/main/java/io/flutter/plugins/GeneratedPluginRegistrant.java',
    'package io.flutter.plugins;\n\npublic class GeneratedPluginRegistrant {}\n',
  );
}

void groovyGradle({String package = 'com.example.app'}) {
  write('android/app/build.gradle', '''
android {
    namespace "$package"
    defaultConfig {
        // applicationId "com.commented.out"
        applicationId "$package"
        minSdkVersion 21
    }
    flavorDimensions "env"
    productFlavors {
        dev {
            dimension "env"
            applicationId "$package.dev"
        }
    }
}
''');
}

void iosProject() {
  write('ios/Runner/Info.plist', '''<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0">
<dict>
\t<key>CFBundleDisplayName</key>
\t<string>Runner</string>
\t<key>CFBundleName</key>
\t<string>runner</string>
</dict>
</plist>
''');
  write('ios/Runner.xcodeproj/project.pbxproj', r'''
				PRODUCT_BUNDLE_IDENTIFIER = com.example.app;
				PRODUCT_BUNDLE_IDENTIFIER = com.example.app;
				PRODUCT_BUNDLE_IDENTIFIER = com.example.app.RunnerTests;
				PRODUCT_BUNDLE_IDENTIFIER = com.example.app.ShareExtension;
				PRODUCT_BUNDLE_IDENTIFIER = "$(PRODUCT_BUNDLE_IDENTIFIER).Variable";
''');
}

void macosProject() {
  write(
    'macos/Runner/Configs/AppInfo.xcconfig',
    'PRODUCT_NAME = app\n'
        'PRODUCT_BUNDLE_IDENTIFIER = com.example.app\n'
        'PRODUCT_COPYRIGHT = Copyright\n',
  );
  write(
    'macos/Runner.xcodeproj/project.pbxproj',
    '\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.example.app.RunnerTests;\n'
        '\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.example.app.RunnerTests;\n',
  );
}

void webProject() {
  write(
    'web/index.html',
    '<html><head><title>app</title>\n'
        '<meta name="apple-mobile-web-app-title" content="app">\n'
        '</head></html>\n',
  );
  write(
    'web/manifest.json',
    '{"name": "app", "short_name": "app", "icons": []}',
  );
}

void windowsProject() {
  write(
    'windows/runner/main.cpp',
    'if (!window.CreateAndShow(L"app", origin, size)) {\n  return 1;\n}\n',
  );
  write('windows/runner/Runner.rc', r'''
      VALUE "FileDescription", "app" "\0"
      VALUE "InternalName", "app" "\0"
      VALUE "OriginalFilename", "app.exe" "\0"
      VALUE "ProductName", "app" "\0"
''');
  write('windows/CMakeLists.txt', 'set(BINARY_NAME "app")\n');
}

void linuxProject() {
  write(
    'linux/runner/my_application.cc',
    'gtk_header_bar_set_title(header_bar, "app");\n'
        'gtk_window_set_title(window, "app");\n',
  );
  write('linux/CMakeLists.txt', 'set(APPLICATION_ID "com.example.app")\n');
}

// -----------------------------------------------------------------------------
// Tests
// -----------------------------------------------------------------------------

void main() {
  setUp(() {
    _originalDirectory = Directory.current;
    _project = Directory.systemTemp.createTempSync('rebrand_kit_test_');
    Directory.current = _project;
  });

  tearDown(() {
    Directory.current = _originalDirectory;
    _project.deleteSync(recursive: true);
  });

  group('Validators and parsing', () {
    test('package IDs', () {
      Validators.packageId('com.company.app');
      Validators.packageId('com.company.my_app2');
      for (final bad in [
        'myapp',
        'com..app',
        'com.1abc.app',
        'com.my-company.app',
        'com.company.',
      ]) {
        expect(() => Validators.packageId(bad), throwsException, reason: bad);
      }
    });

    test('versions', () {
      Validators.version('1.0.0');
      Validators.version('1.2.0+15');
      for (final bad in ['1.0', 'abc', '1.0.0+', 'v1.0.0']) {
        expect(() => Validators.version(bad), throwsException, reason: bad);
      }
    });

    test('notification icon names', () {
      expect(
        Validators.resourceName('ic_stat_notification'),
        'ic_stat_notification',
      );
      expect(Validators.resourceName('ic_stat.png'), 'ic_stat');
      expect(() => Validators.resourceName('IC-Bad'), throwsException);
    });

    test('hex colors', () {
      expect(ImageUtils.normalizeHex('#fff'), '#FFFFFF');
      expect(ImageUtils.normalizeHex('abcdef'), '#ABCDEF');
      expect(ImageUtils.parseHexColor('#1E1E2E').r, 30);
      expect(() => ImageUtils.normalizeHex('#12345'), throwsException);
      expect(() => ImageUtils.normalizeHex('blue'), throwsException);
    });

    test('escapers', () {
      expect(
        Escapers.xml('Tom & "Jerry" <3'),
        'Tom &amp; &quot;Jerry&quot; &lt;3',
      );
      expect(Escapers.cString('say "hi"'), r'say \"hi\"');
      expect(Escapers.rcString('say "hi"'), 'say ""hi""');
      expect(Escapers.cppWideString('Café 日本'), r'Caf\u00e9 \u65e5\u672c');
      expect(Escapers.cppWideString('😀'), r'\U0001f600');
      expect(jsonDecode('"${Escapers.json('a"b\\c')}"'), 'a"b\\c');
    });

    test('non-square master images are padded, not stretched', () {
      writeLogo(width: 300, height: 200);
      final image = ImageUtils.loadAndValidateIcon('logo.png');
      expect(image.width, 300);
      expect(image.height, 300);
      expect(image.numChannels, 4);
    });

    test('transparency detection', () {
      writeLogo();
      writeOpaqueLogo();
      expect(
        ImageUtils.hasTransparency(ImageUtils.loadAndValidateIcon('logo.png')),
        isTrue,
      );
      expect(
        ImageUtils.hasTransparency(
          ImageUtils.loadAndValidateIcon('opaque.png'),
        ),
        isFalse,
      );
    });
  });

  group('App name', () {
    const name = 'Tom & "Jerry" <3';

    test('is escaped for every platform file format', () {
      androidProject();
      iosProject();
      macosProject();
      webProject();
      windowsProject();
      linuxProject();

      MetadataService.updateAppName(name);

      // Android: only <application> is changed, the activity label is kept.
      final manifest = read('android/app/src/main/AndroidManifest.xml');
      expect(
        manifest,
        contains('android:label="Tom &amp; &quot;Jerry&quot; &lt;3"'),
      );
      expect(manifest, contains('android:label="Main Screen"'));

      // iOS.
      final plist = read('ios/Runner/Info.plist');
      expect(
        plist,
        contains('<string>Tom &amp; &quot;Jerry&quot; &lt;3</string>'),
      );

      // macOS.
      expect(
        read('macos/Runner/Configs/AppInfo.xcconfig'),
        contains('PRODUCT_NAME = $name'),
      );

      // Web.
      expect(
        read('web/index.html'),
        contains('<title>Tom &amp; &quot;Jerry&quot; &lt;3</title>'),
      );
      final webManifest =
          jsonDecode(read('web/manifest.json')) as Map<String, dynamic>;
      expect(webManifest['name'], name);
      expect(webManifest['short_name'], name);

      // Windows.
      expect(
        read('windows/runner/main.cpp'),
        contains(r'window.CreateAndShow(L"Tom & \"Jerry\" <3"'),
      );
      final rc = read('windows/runner/Runner.rc');
      expect(
        rc,
        contains(r'VALUE "FileDescription", "Tom & ""Jerry"" <3" "\0"'),
      );
      expect(rc, contains(r'VALUE "ProductName", "Tom & ""Jerry"" <3" "\0"'));

      // Linux.
      final linux = read('linux/runner/my_application.cc');
      expect(
        linux,
        contains(r'gtk_window_set_title(window, "Tom & \"Jerry\" <3");'),
      );
      expect(
        linux,
        contains(
          r'gtk_header_bar_set_title(header_bar, "Tom & \"Jerry\" <3");',
        ),
      );
    });

    test('Windows keeps window.Create vs window.CreateAndShow', () {
      write('windows/runner/main.cpp', 'window.Create(L"a", origin, size);\n');
      MetadataService.updateAppName('Shop');
      expect(
        read('windows/runner/main.cpp'),
        contains('window.Create(L"Shop"'),
      );

      write(
        'windows/runner/main.cpp',
        'window.CreateAndShow(L"a", origin, size);\n',
      );
      MetadataService.updateAppName('Shop');
      expect(
        read('windows/runner/main.cpp'),
        contains('window.CreateAndShow(L"Shop"'),
      );
    });

    test('iOS inserts CFBundleDisplayName when it is missing', () {
      write(
        'ios/Runner/Info.plist',
        '<plist><dict>\n\t<key>CFBundleName</key>\n\t<string>x</string>\n</dict></plist>\n',
      );
      MetadataService.updateAppName('Shop');
      final plist = read('ios/Runner/Info.plist');
      expect(plist, contains('<key>CFBundleDisplayName</key>'));
      expect(plist, contains('<string>Shop</string>'));
    });
  });

  group('Package ID', () {
    test('rejects invalid IDs before touching any file', () {
      androidProject();
      groovyGradle();
      final before = read('android/app/build.gradle');
      expect(() => MetadataService.updatePackageId('myapp'), throwsException);
      expect(read('android/app/build.gradle'), before);
    });

    test(
      'Groovy Gradle: only defaultConfig changes, flavors and comments stay',
      () {
        androidProject();
        groovyGradle();
        MetadataService.updatePackageId('com.acme.shop');

        final gradle = read('android/app/build.gradle');
        expect(gradle, contains('namespace "com.acme.shop"'));
        expect(gradle, contains('        applicationId "com.acme.shop"'));
        expect(gradle, contains('// applicationId "com.commented.out"'));
        expect(gradle, contains('applicationId "com.example.app.dev"'));
      },
    );

    test('Kotlin DSL and "=" syntax are supported', () {
      androidProject();
      write('android/app/build.gradle.kts', '''
android {
    namespace = "com.example.app"
    defaultConfig {
        applicationId = "com.example.app"
    }
}
''');
      MetadataService.updatePackageId('com.acme.shop');

      final gradle = read('android/app/build.gradle.kts');
      expect(gradle, contains('namespace = "com.acme.shop"'));
      expect(gradle, contains('applicationId = "com.acme.shop"'));
    });

    test('Groovy Gradle with "=" assignments is supported', () {
      androidProject();
      write('android/app/build.gradle', '''
android {
    namespace = "com.example.app"
    defaultConfig {
        applicationId = "com.example.app"
    }
}
''');
      MetadataService.updatePackageId('com.acme.shop');
      final gradle = read('android/app/build.gradle');
      expect(gradle, contains('namespace = "com.acme.shop"'));
      expect(gradle, contains('applicationId = "com.acme.shop"'));
    });

    test('migrates the Kotlin tree, imports and manifest', () {
      androidProject();
      groovyGradle();
      write(
        'android/app/src/debug/AndroidManifest.xml',
        '<manifest package="com.example.app"></manifest>',
      );

      MetadataService.updatePackageId('com.acme.shop');

      const root = 'android/app/src/main/kotlin';
      final activity = read('$root/com/acme/shop/MainActivity.kt');
      expect(activity, contains('package com.acme.shop\n'));
      expect(activity, contains('import com.acme.shop.utils.Helper'));
      expect(
        activity,
        contains('import io.flutter.embedding.android.FlutterActivity'),
      );
      expect(
        read('$root/com/acme/shop/utils/Helper.kt'),
        contains('package com.acme.shop.utils'),
      );

      // Old folders are pruned, unrelated code is untouched.
      expect(dirExists('$root/com/example'), isFalse);
      expect(fileExists('$root/org/other/Other.kt'), isTrue);
      expect(read('$root/org/other/Other.kt'), contains('package org.other'));

      // Flutter engine files stay where they are, unchanged.
      final registrant = read(
        'android/app/src/main/java/io/flutter/plugins/GeneratedPluginRegistrant.java',
      );
      expect(registrant, contains('package io.flutter.plugins;'));

      expect(
        read('android/app/src/main/AndroidManifest.xml'),
        contains('package="com.acme.shop"'),
      );
      expect(
        read('android/app/src/debug/AndroidManifest.xml'),
        contains('package="com.acme.shop"'),
      );
    });

    test('a package whose path contains "io/flutter" is still migrated', () {
      // "com/studio/flutterapp" contains the substring "io/flutter".
      androidProject(package: 'com.studio.flutterapp');
      groovyGradle(package: 'com.studio.flutterapp');

      MetadataService.updatePackageId('com.acme.shop');

      const root = 'android/app/src/main/kotlin';
      expect(fileExists('$root/com/acme/shop/MainActivity.kt'), isTrue);
      expect(dirExists('$root/com/studio'), isFalse);
    });

    test('detects the base package even without Gradle hints', () {
      androidProject();
      write(
        'android/app/src/main/AndroidManifest.xml',
        '<manifest></manifest>',
      );

      MetadataService.updatePackageId('com.acme.shop');

      const root = 'android/app/src/main/kotlin';
      expect(fileExists('$root/com/acme/shop/MainActivity.kt'), isTrue);
      expect(fileExists('$root/com/acme/shop/utils/Helper.kt'), isTrue);
    });

    test('is idempotent', () {
      androidProject();
      groovyGradle();
      iosProject();
      macosProject();
      windowsProject();
      linuxProject();

      MetadataService.updatePackageId('com.acme.shop');
      final first = [
        snapshot('android/app/src/main/kotlin'),
        read('android/app/build.gradle'),
        read('android/app/src/main/AndroidManifest.xml'),
        read('ios/Runner.xcodeproj/project.pbxproj'),
        read('macos/Runner.xcodeproj/project.pbxproj'),
        read('windows/runner/Runner.rc'),
      ];

      MetadataService.updatePackageId('com.acme.shop');
      final second = [
        snapshot('android/app/src/main/kotlin'),
        read('android/app/build.gradle'),
        read('android/app/src/main/AndroidManifest.xml'),
        read('ios/Runner.xcodeproj/project.pbxproj'),
        read('macos/Runner.xcodeproj/project.pbxproj'),
        read('windows/runner/Runner.rc'),
      ];

      expect(second, first);
    });

    test(
      'iOS: tests and extensions keep their suffix, variables are untouched',
      () {
        iosProject();
        MetadataService.updatePackageId('com.acme.shop');

        final pbxproj = read('ios/Runner.xcodeproj/project.pbxproj');
        expect(
          'PRODUCT_BUNDLE_IDENTIFIER = com.acme.shop;'
              .allMatches(pbxproj)
              .length,
          2,
        );
        expect(
          pbxproj,
          contains('PRODUCT_BUNDLE_IDENTIFIER = com.acme.shop.RunnerTests;'),
        );
        expect(
          pbxproj,
          contains('PRODUCT_BUNDLE_IDENTIFIER = com.acme.shop.ShareExtension;'),
        );
        expect(pbxproj, contains(r'"$(PRODUCT_BUNDLE_IDENTIFIER).Variable"'));
      },
    );

    test(
      'iOS: an ID containing "widget" or "extension" is not mistaken for a target',
      () {
        iosProject();
        MetadataService.updatePackageId('com.acme.widgetstore');
        MetadataService.updatePackageId('com.acme.widgetstore');

        final pbxproj = read('ios/Runner.xcodeproj/project.pbxproj');
        expect(pbxproj, isNot(contains('com.acme.widgetstore.widgetstore')));
        expect(
          pbxproj,
          contains('PRODUCT_BUNDLE_IDENTIFIER = com.acme.widgetstore;'),
        );
        expect(
          pbxproj,
          contains(
            'PRODUCT_BUNDLE_IDENTIFIER = com.acme.widgetstore.RunnerTests;',
          ),
        );
      },
    );

    test('macOS: the test target keeps its suffix', () {
      macosProject();
      MetadataService.updatePackageId('com.acme.shop');

      expect(
        read('macos/Runner/Configs/AppInfo.xcconfig'),
        contains('PRODUCT_BUNDLE_IDENTIFIER = com.acme.shop\n'),
      );
      final pbxproj = read('macos/Runner.xcodeproj/project.pbxproj');
      expect(
        pbxproj,
        contains('PRODUCT_BUNDLE_IDENTIFIER = com.acme.shop.RunnerTests;'),
      );
      expect(
        pbxproj,
        isNot(contains('PRODUCT_BUNDLE_IDENTIFIER = com.acme.shop;')),
      );
    });

    test('Windows and Linux metadata', () {
      windowsProject();
      linuxProject();
      MetadataService.updatePackageId('com.acme.shop');

      expect(
        read('windows/CMakeLists.txt'),
        contains('set(BINARY_NAME "shop")'),
      );
      final rc = read('windows/runner/Runner.rc');
      expect(rc, contains(r'VALUE "InternalName", "shop" "\0"'));
      expect(rc, contains(r'VALUE "OriginalFilename", "shop.exe" "\0"'));
      expect(
        read('linux/CMakeLists.txt'),
        contains('set(APPLICATION_ID "com.acme.shop")'),
      );
    });
  });

  group('Version', () {
    test('updates pubspec.yaml and rejects invalid versions', () {
      write('pubspec.yaml', 'name: demo\nversion: 1.0.0+1\n');
      MetadataService.updateVersion('2.3.4+7');
      expect(read('pubspec.yaml'), contains('version: 2.3.4+7'));
      expect(() => MetadataService.updateVersion('2.3'), throwsException);
    });
  });

  group('Launcher icons', () {
    void allPlatforms() {
      write(
        'android/app/src/main/AndroidManifest.xml',
        '<manifest>\n<application android:label="a">\n</application>\n</manifest>\n',
      );
      Directory('ios').createSync();
      Directory('macos').createSync();
      write('web/index.html', '<html></html>');
      Directory('windows').createSync();
      Directory('linux').createSync();
    }

    test('generates every platform and skips missing ones', () {
      writeLogo();
      write('android/app/src/main/AndroidManifest.xml', _manifest);
      final generated = ImageService.generateLauncherIcons(
        iconPath: 'logo.png',
        bgColorHex: '#112233',
      );
      expect(generated, ['Android']);
      expect(dirExists('ios'), isFalse);
      expect(dirExists('macos'), isFalse);
      expect(dirExists('windows'), isFalse);
      expect(dirExists('linux'), isFalse);
    });

    test(
      'Android: round icons are circular and the manifest references them',
      () {
        writeLogo();
        allPlatforms();
        final generated = ImageService.generateLauncherIcons(
          iconPath: 'logo.png',
          bgColorHex: '#112233',
        );
        expect(generated, [
          'Android',
          'iOS',
          'macOS',
          'Web',
          'Windows',
          'Linux',
        ]);

        const res = 'android/app/src/main/res';
        final square = decode('$res/mipmap-xxxhdpi/ic_launcher.png');
        final round = decode('$res/mipmap-xxxhdpi/ic_launcher_round.png');
        expect(square.width, 192);
        expect(round.width, 192);
        expect(
          round.getPixel(0, 0).a,
          0,
          reason: 'corner of the round icon is transparent',
        );
        expect(round.getPixel(96, 96).a, 255);
        expect(square.numChannels, 3, reason: 'square icon stays opaque (RGB)');

        expect(
          decode('$res/mipmap-xxxhdpi/ic_launcher_foreground.png').width,
          432,
        );
        expect(
          fileExists('$res/mipmap-xxhdpi/ic_launcher_monochrome.png'),
          isTrue,
        );
        expect(fileExists('$res/mipmap-anydpi-v26/ic_launcher.xml'), isTrue);
        expect(
          fileExists('$res/mipmap-anydpi-v26/ic_launcher_round.xml'),
          isTrue,
        );

        final manifest = read('android/app/src/main/AndroidManifest.xml');
        expect(manifest, contains('android:icon="@mipmap/ic_launcher"'));
        expect(
          manifest,
          contains('android:roundIcon="@mipmap/ic_launcher_round"'),
        );
      },
    );

    test('Android: the adaptive background color follows config changes', () {
      writeLogo();
      write('android/app/src/main/AndroidManifest.xml', _manifest);
      write(
        'android/app/src/main/res/values/colors.xml',
        '<resources><color name="brand">#000000</color></resources>',
      );

      ImageService.generateLauncherIcons(
        iconPath: 'logo.png',
        bgColorHex: '#112233',
      );
      var colors = read('android/app/src/main/res/values/colors.xml');
      expect(
        colors,
        contains('<color name="ic_launcher_background">#112233</color>'),
      );
      expect(colors, contains('<color name="brand">#000000</color>'));

      ImageService.generateLauncherIcons(
        iconPath: 'logo.png',
        bgColorHex: '#445566',
      );
      colors = read('android/app/src/main/res/values/colors.xml');
      expect(
        colors,
        contains('<color name="ic_launcher_background">#445566</color>'),
      );
      expect(colors, isNot(contains('#112233')));
      expect(colors, contains('<color name="brand">#000000</color>'));
    });

    test('Android: a self-closing <resources/> colors.xml is handled', () {
      writeLogo();
      write('android/app/src/main/AndroidManifest.xml', _manifest);
      write('android/app/src/main/res/values/colors.xml', '<resources />');
      ImageService.generateLauncherIcons(
        iconPath: 'logo.png',
        bgColorHex: '#112233',
      );
      expect(
        read('android/app/src/main/res/values/colors.xml'),
        contains('<color name="ic_launcher_background">#112233</color>'),
      );
    });

    test(
      'iOS: standard catalog is complete, opaque, and has Dark and Tinted',
      () {
        writeLogo();
        allPlatforms();
        ImageService.generateLauncherIcons(
          iconPath: 'logo.png',
          bgColorHex: '#112233',
        );

        const dir = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';
        final contents =
            jsonDecode(read('$dir/Contents.json')) as Map<String, dynamic>;
        final images = (contents['images'] as List)
            .cast<Map<String, dynamic>>();

        for (final image in images) {
          expect(
            fileExists('$dir/${image['filename']}'),
            isTrue,
            reason: '${image['filename']} is referenced but missing',
          );
        }

        // Required slots.
        bool has(String idiom, String size, String scale) => images.any(
          (i) =>
              i['idiom'] == idiom && i['size'] == size && i['scale'] == scale,
        );
        expect(has('iphone', '60x60', '3x'), isTrue);
        expect(has('iphone', '20x20', '2x'), isTrue);
        expect(has('ipad', '20x20', '1x'), isTrue);
        expect(has('ipad', '29x29', '1x'), isTrue);
        expect(has('ipad', '40x40', '1x'), isTrue);
        expect(has('ipad', '76x76', '1x'), isTrue);
        expect(has('ipad', '83.5x83.5', '2x'), isTrue);
        expect(has('ios-marketing', '1024x1024', '1x'), isTrue);

        // Dark and Tinted appearances.
        String? appearanceOf(Map<String, dynamic> image) {
          final list = image['appearances'] as List?;
          return list == null ? null : (list.first as Map)['value'] as String;
        }

        expect(images.where((i) => appearanceOf(i) == 'dark').length, 1);
        expect(images.where((i) => appearanceOf(i) == 'tinted').length, 1);

        // Sizes are exact and light icons carry no alpha channel (App Store).
        final light = decode('$dir/Icon-App-60x60@3x.png');
        expect(light.width, 180);
        expect(light.numChannels, 3);
        expect(decode('$dir/Icon-App-83.5x83.5@2x.png').width, 167);
        expect(decode('$dir/Icon-App-Dark-1024x1024@1x.png').width, 1024);
        expect(decode('$dir/Icon-App-Tinted-1024x1024@1x.png').width, 1024);
      },
    );

    test('iOS: a nearly black logo is inverted on the Dark icon', () {
      writeDiscLogo(10, 10, 10);
      allPlatforms();
      ImageService.generateLauncherIcons(
        iconPath: 'logo.png',
        bgColorHex: '#FFFFFF',
      );

      const dir = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';
      final dark = decode('$dir/Icon-App-Dark-1024x1024@1x.png');
      // The canvas stays dark and the logo turns light.
      expect(dark.getPixel(5, 5).r, 26);
      expect(dark.getPixel(512, 512).r, greaterThan(230));

      // The light icon is not touched.
      final light = decode('$dir/Icon-App-1024x1024@1x.png');
      expect(light.getPixel(5, 5).r, 255);
      expect(light.getPixel(512, 512).r, lessThan(40));
    });

    test('iOS: a colorful or light logo is not changed on the Dark icon', () {
      allPlatforms();
      for (final color in [
        [220, 20, 60],
        [255, 255, 255],
      ]) {
        writeDiscLogo(color[0], color[1], color[2]);
        ImageService.generateLauncherIcons(
          iconPath: 'logo.png',
          bgColorHex: '#FFFFFF',
        );
        const dir = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';
        final dark = decode('$dir/Icon-App-Dark-1024x1024@1x.png');
        expect(dark.getPixel(5, 5).r, 26, reason: 'canvas for $color');
        expect(
          dark.getPixel(512, 512).r,
          inInclusiveRange(color[0] - 3, color[0]),
          reason: 'logo for $color',
        );
      }
    });

    test('lowContrastShare: black logo vs dark canvas and a blank image', () {
      writeDiscLogo(0, 0, 0);
      final black = ImageUtils.loadAndValidateIcon('logo.png');
      final dark = img.ColorRgb8(26, 26, 26);
      expect(ImageUtils.lowContrastShare(black, dark)!, greaterThan(0.99));
      expect(
        ImageUtils.lowContrastShare(black, img.ColorRgb8(255, 255, 255))!,
        0,
      );
      final blank = img.Image(width: 8, height: 8, numChannels: 4);
      expect(ImageUtils.lowContrastShare(blank, dark), isNull);
    });

    test('iOS: stale catalog files from older runs are removed', () {
      writeLogo();
      allPlatforms();
      const dir = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';
      write('$dir/Icon-App-38x38@2x.png', 'stale');
      write('$dir/Icon-App-Dark-60x60@3x.png', 'stale');
      write('$dir/my-own-file.txt', 'keep');

      ImageService.generateLauncherIcons(
        iconPath: 'logo.png',
        bgColorHex: '#112233',
      );

      expect(fileExists('$dir/Icon-App-38x38@2x.png'), isFalse);
      expect(fileExists('$dir/Icon-App-Dark-60x60@3x.png'), isFalse);
      expect(fileExists('$dir/my-own-file.txt'), isTrue);
    });

    test('macOS, Web and Linux outputs', () {
      writeLogo();
      allPlatforms();
      ImageService.generateLauncherIcons(
        iconPath: 'logo.png',
        bgColorHex: '#112233',
      );

      const mac = 'macos/Runner/Assets.xcassets/AppIcon.appiconset';
      final contents =
          jsonDecode(read('$mac/Contents.json')) as Map<String, dynamic>;
      for (final image
          in (contents['images'] as List).cast<Map<String, dynamic>>()) {
        expect(fileExists('$mac/${image['filename']}'), isTrue);
      }
      expect(decode('$mac/app_icon_1024.png').width, 1024);

      expect(decode('web/favicon.png').width, 32);
      expect(decode('web/icons/Icon-192.png').width, 192);
      expect(decode('web/icons/Icon-512.png').width, 512);
      expect(decode('web/icons/Icon-maskable-192.png').width, 192);
      expect(decode('web/icons/Icon-maskable-512.png').width, 512);

      expect(decode('linux/runner/assets/app_icon.png').width, 256);
    });

    test('Windows: valid multi-resolution .ico with transparency', () {
      writeLogo();
      allPlatforms();
      ImageService.generateLauncherIcons(
        iconPath: 'logo.png',
        bgColorHex: '#112233',
      );

      final bytes = File(
        'windows/runner/resources/app_icon.ico',
      ).readAsBytesSync();
      final data = ByteData.sublistView(bytes);
      expect(data.getUint16(0, Endian.little), 0, reason: 'reserved');
      expect(data.getUint16(2, Endian.little), 1, reason: 'type: icon');
      final count = data.getUint16(4, Endian.little);
      expect(count, 4);

      final widths = <int>[];
      for (int i = 0; i < count; i++) {
        final entry = 6 + i * 16;
        widths.add(data.getUint8(entry));
        final size = data.getUint32(entry + 8, Endian.little);
        final offset = data.getUint32(entry + 12, Endian.little);
        expect(offset + size <= bytes.length, isTrue);
        expect(bytes.sublist(offset, offset + 4), [0x89, 0x50, 0x4E, 0x47]);
      }
      expect(widths, [16, 32, 48, 0], reason: '0 means 256 px');

      // The largest frame keeps the transparent corners of the master image.
      final lastEntry = 6 + 3 * 16;
      final size = data.getUint32(lastEntry + 8, Endian.little);
      final offset = data.getUint32(lastEntry + 12, Endian.little);
      final frame = img.decodePng(
        Uint8List.sublistView(bytes, offset, offset + size),
      )!;
      expect(frame.width, 256);
      expect(frame.getPixel(0, 0).a, 0);
    });

    test('bad colors fail with a clear error', () {
      writeLogo();
      write('android/app/src/main/AndroidManifest.xml', _manifest);
      expect(
        () => ImageService.generateLauncherIcons(
          iconPath: 'logo.png',
          bgColorHex: 'blue',
        ),
        throwsException,
      );
    });
  });

  group('Notification icons', () {
    test('white silhouettes, all densities, stale default removed', () {
      writeLogo();
      write(
        'android/app/src/main/res/drawable-mdpi/ic_notification.png',
        'stale',
      );

      final generated = ImageService.generateNotificationIcons(
        'logo.png',
        iconName: 'ic_stat_notification',
      );
      expect(generated, isTrue);

      const res = 'android/app/src/main/res';
      const sizes = {
        'drawable-mdpi': 24,
        'drawable-hdpi': 36,
        'drawable-xhdpi': 48,
        'drawable-xxhdpi': 72,
        'drawable-xxxhdpi': 96,
      };
      sizes.forEach((folder, size) {
        final icon = decode('$res/$folder/ic_stat_notification.png');
        expect(icon.width, size);
        expect(icon.height, size);
      });

      final xxxhdpi = decode('$res/drawable-xxxhdpi/ic_stat_notification.png');
      final center = xxxhdpi.getPixel(48, 48);
      expect([center.r, center.g, center.b, center.a], [255, 255, 255, 255]);
      expect(xxxhdpi.getPixel(0, 0).a, 0);

      expect(fileExists('$res/drawable-mdpi/ic_notification.png'), isFalse);
    });

    test('does nothing without an android/ folder and rejects bad names', () {
      writeLogo();
      expect(ImageService.generateNotificationIcons('logo.png'), isFalse);
      expect(dirExists('android'), isFalse);

      Directory('android').createSync();
      expect(
        () => ImageService.generateNotificationIcons(
          'logo.png',
          iconName: 'IC-Bad',
        ),
        throwsException,
      );
    });
  });

  group('Native splash', () {
    const storyboard = r'''
<document>
  <view key="view" contentMode="scaleToFill" id="Ze5-6b-2t3">
    <subviews>
      <imageView image="LaunchImage" id="YRO-k0-Ey4"/>
    </subviews>
    <color key="backgroundColor" red="1" green="1" blue="1" alpha="1" colorSpace="custom" customColorSpace="sRGB"/>
  </view>
</document>
''';

    test('Android: density assets, drawable-v21 and merged Android 12 styles', () {
      writeLogo();
      const res = 'android/app/src/main/res';
      write('$res/drawable/splash_logo.png', 'stale single-density asset');
      write(
        '$res/drawable-v21/launch_background.xml',
        '<layer-list><item android:drawable="?android:colorBackground"/></layer-list>',
      );
      write(
        '$res/values/colors.xml',
        '<resources><color name="brand">#000000</color><color name="splash_color">#ABCDEF</color></resources>',
      );
      write('$res/values-v31/styles.xml', '''
<resources>
    <style name="Other" parent="x"><item name="a">b</item></style>
    <style name="LaunchTheme" parent="@android:style/Theme.Light.NoTitleBar">
        <item name="android:forceDarkAllowed">false</item>
    </style>
</resources>
''');

      final platforms = SplashService.generateNativeSplash(
        'logo.png',
        '#1E1E2E',
      );
      expect(platforms, ['Android']);

      // Density-specific assets (288dp canvas).
      expect(decode('$res/drawable-mdpi/splash_logo.png').width, 288);
      expect(decode('$res/drawable-xhdpi/splash_logo.png').width, 576);
      expect(decode('$res/drawable-xxxhdpi/splash_logo.png').width, 1152);
      expect(fileExists('$res/drawable/splash_logo.png'), isFalse);

      // The file that wins on API 21+ is updated.
      expect(
        read('$res/drawable-v21/launch_background.xml'),
        contains('@color/splash_color'),
      );
      expect(
        read('$res/drawable/launch_background.xml'),
        contains('@drawable/splash_logo'),
      );

      // colors.xml: the entry is replaced, other colors are kept.
      final colors = read('$res/values/colors.xml');
      expect(colors, contains('<color name="splash_color">#1E1E2E</color>'));
      expect(colors, isNot(contains('#ABCDEF')));
      expect(colors, contains('<color name="brand">#000000</color>'));

      // values-v31/styles.xml is merged, not replaced.
      final styles = read('$res/values-v31/styles.xml');
      expect(styles, contains('<style name="Other"'));
      expect(styles, contains('android:forceDarkAllowed'));
      expect(styles, contains('android:windowSplashScreenBackground'));
      expect(styles, contains('android:windowSplashScreenAnimatedIcon'));

      // Running again does not duplicate items.
      SplashService.generateNativeSplash('logo.png', '#1E1E2E');
      final again = read('$res/values-v31/styles.xml');
      expect('windowSplashScreenBackground'.allMatches(again).length, 1);
    });

    test('iOS: scaled launch images and storyboard background color', () {
      writeLogo();
      write('ios/Runner/Base.lproj/LaunchScreen.storyboard', storyboard);

      final platforms = SplashService.generateNativeSplash(
        'logo.png',
        '#1E1E2E',
      );
      expect(platforms, ['iOS']);

      const set = 'ios/Runner/Assets.xcassets/LaunchImage.imageset';
      expect(decode('$set/LaunchImage.png').width, 150);
      expect(decode('$set/LaunchImage@2x.png').width, 300);
      expect(decode('$set/LaunchImage@3x.png').width, 450);

      final updated = read('ios/Runner/Base.lproj/LaunchScreen.storyboard');
      expect(updated, contains('red="0.11765" green="0.11765" blue="0.18039"'));
      expect(updated, isNot(contains('red="1" green="1" blue="1"')));
    });

    const fullStoryboard = r'''
<document>
  <scenes>
    <scene>
      <view key="view" contentMode="scaleToFill" id="Ze5-6b-2t3">
        <subviews>
          <imageView image="LaunchImage" id="YRO-k0-Ey4"/>
        </subviews>
        <color key="backgroundColor" red="1" green="1" blue="1" alpha="1" colorSpace="custom" customColorSpace="sRGB"/>
        <constraints>
          <constraint firstItem="YRO-k0-Ey4" firstAttribute="centerX" secondItem="Ze5-6b-2t3" secondAttribute="centerX" id="1a2-6s-vTC"/>
        </constraints>
      </view>
    </scene>
  </scenes>
  <resources>
    <image name="LaunchImage" width="168" height="185"/>
  </resources>
</document>
''';

    test('Android: dark mode and branding assets, drawables and styles', () {
      writeLogo();
      writeBlock('dark.png');
      writeBlock('branding.png', width: 400, height: 160);
      const res = 'android/app/src/main/res';
      write('android/app/src/main/AndroidManifest.xml', _manifest);

      final platforms = SplashService.generateNativeSplash(
        'logo.png',
        '#FFFFFF',
        darkImagePath: 'dark.png',
        darkHexColor: '#101010',
        brandingImagePath: 'branding.png',
      );
      expect(platforms, ['Android']);

      expect(decode('$res/drawable-xxxhdpi/splash_logo_dark.png').width, 1152);
      expect(decode('$res/drawable-mdpi/splash_branding.png').width, 200);
      expect(decode('$res/drawable-mdpi/splash_branding.png').height, 80);
      expect(decode('$res/drawable-xxxhdpi/splash_branding.png').height, 320);
      expect(
        fileExists('$res/drawable-mdpi/splash_branding_dark.png'),
        isFalse,
      );

      expect(
        read('$res/values/colors.xml'),
        contains('<color name="splash_color">#FFFFFF</color>'),
      );
      expect(
        read('$res/values-night/colors.xml'),
        contains('<color name="splash_color">#101010</color>'),
      );

      final light = read('$res/drawable/launch_background.xml');
      expect(light, contains('@drawable/splash_logo"'));
      expect(light, contains('@drawable/splash_branding'));
      final night = read('$res/drawable-night/launch_background.xml');
      expect(night, contains('@drawable/splash_logo_dark'));
      expect(night, contains('@drawable/splash_branding'));

      final v31 = read('$res/values-v31/styles.xml');
      expect(v31, contains('android:windowSplashScreenBrandingImage'));
      final nightV31 = read('$res/values-night-v31/styles.xml');
      expect(nightV31, contains('@drawable/splash_logo_dark'));
      expect(nightV31, contains('Theme.Black.NoTitleBar'));
    });

    test(
      'Android: without a dark color the dark theme keeps the given color',
      () {
        writeLogo();
        writeBlock('dark.png');
        const res = 'android/app/src/main/res';
        write('android/app/src/main/AndroidManifest.xml', _manifest);

        SplashService.generateNativeSplash(
          'logo.png',
          '#336699',
          darkImagePath: 'dark.png',
        );

        // No values-night color is written, so night mode resolves
        // @color/splash_color to the configured color instead of black.
        expect(fileExists('$res/values-night/colors.xml'), isFalse);
        expect(
          read('$res/values/colors.xml'),
          contains('<color name="splash_color">#336699</color>'),
        );
        expect(
          read('$res/values-night-v31/styles.xml'),
          contains('@color/splash_color'),
        );
      },
    );

    test(
      'Android: a dark Android 12 theme is added for projects with values-night',
      () {
        writeLogo();
        const res = 'android/app/src/main/res';
        write('$res/values-night/styles.xml', '''
<resources>
    <style name="LaunchTheme" parent="@android:style/Theme.Black.NoTitleBar">
        <item name="android:windowBackground">@drawable/launch_background</item>
    </style>
</resources>
''');

        SplashService.generateNativeSplash('logo.png', '#FFFFFF');
        final night = read('$res/values-night-v31/styles.xml');
        expect(night, contains('android:windowSplashScreenAnimatedIcon'));
        expect(night, contains('@drawable/splash_logo'));
        expect(
          fileExists('$res/drawable-night/launch_background.xml'),
          isFalse,
        );

        // An existing values-night-v31 file is merged, not replaced.
        write('$res/values-night-v31/styles.xml', '''
<resources>
    <style name="Other" parent="x"><item name="a">b</item></style>
    <style name="LaunchTheme" parent="@android:style/Theme.Black.NoTitleBar">
        <item name="android:forceDarkAllowed">false</item>
    </style>
</resources>
''');
        SplashService.generateNativeSplash('logo.png', '#FFFFFF');
        final merged = read('$res/values-night-v31/styles.xml');
        expect(merged, contains('<style name="Other"'));
        expect(merged, contains('android:forceDarkAllowed'));
        expect(merged, contains('android:windowSplashScreenBackground'));
        expect('windowSplashScreenAnimatedIcon'.allMatches(merged).length, 1);
      },
    );

    test('Android: no night theme without values-night or dark settings', () {
      writeLogo();
      const res = 'android/app/src/main/res';
      write('android/app/src/main/AndroidManifest.xml', _manifest);

      SplashService.generateNativeSplash('logo.png', '#FFFFFF');
      expect(fileExists('$res/values-v31/styles.xml'), isTrue);
      expect(fileExists('$res/values-night-v31/styles.xml'), isFalse);
      expect(fileExists('$res/drawable-night/launch_background.xml'), isFalse);
    });

    test(
      'Android: transparent margins are trimmed so the logo fills the circle',
      () {
        writeLogo(); // a disc that covers about 2/3 of a transparent canvas
        write('android/app/src/main/AndroidManifest.xml', _manifest);

        SplashService.generateNativeSplash('logo.png', '#FFFFFF');
        final canvas = decode(
          'android/app/src/main/res/drawable-xxxhdpi/splash_logo.png',
        );
        expect(canvas.width, 1152);

        // Square artwork gets a diagonal of 188dp: about 133dp (532px) per side.
        final visible = ImageUtils.trimTransparent(canvas);
        expect(visible.width, inInclusiveRange(526, 538));
        expect(visible.height, inInclusiveRange(526, 538));
      },
    );

    test('iOS: dark images, light/dark background and branding image view', () {
      writeLogo();
      writeBlock('dark.png');
      writeBlock('branding.png', width: 400, height: 160);
      write('ios/Runner/Base.lproj/LaunchScreen.storyboard', fullStoryboard);

      void run() => SplashService.generateNativeSplash(
        'logo.png',
        '#1E1E2E',
        darkImagePath: 'dark.png',
        darkHexColor: '#000000',
        brandingImagePath: 'branding.png',
      );
      run();

      const assets = 'ios/Runner/Assets.xcassets';
      expect(decode('$assets/LaunchImage.imageset/LaunchImage.png').width, 150);
      expect(
        decode('$assets/LaunchImage.imageset/LaunchImageDark@3x.png').width,
        450,
      );
      expect(
        decode('$assets/BrandingImage.imageset/BrandingImage.png').width,
        200,
      );
      expect(
        decode('$assets/BrandingImage.imageset/BrandingImage@3x.png').width,
        600,
      );

      final launch =
          jsonDecode(read('$assets/LaunchImage.imageset/Contents.json'))
              as Map<String, dynamic>;
      final images = launch['images'] as List;
      expect(images.length, 6);
      expect(
        images.where((i) => (i as Map).containsKey('appearances')).length,
        3,
      );

      final colorSet =
          jsonDecode(read('$assets/LaunchBackground.colorset/Contents.json'))
              as Map<String, dynamic>;
      expect((colorSet['colors'] as List).length, 2);

      final storyboard = read('ios/Runner/Base.lproj/LaunchScreen.storyboard');
      expect(
        storyboard,
        contains('<color key="backgroundColor" name="LaunchBackground"/>'),
      );
      expect(storyboard, contains('<namedColor name="LaunchBackground">'));
      expect(storyboard, contains('image="BrandingImage"'));
      expect(
        storyboard,
        contains('<image name="BrandingImage" width="200" height="80"/>'),
      );
      expect(storyboard, contains('Brn-bT-002'));

      // Running again must not duplicate anything.
      run();
      final again = read('ios/Runner/Base.lproj/LaunchScreen.storyboard');
      expect('image="BrandingImage"'.allMatches(again).length, 1);
      expect('<namedColor'.allMatches(again).length, 1);
      expect('Brn-cX-001'.allMatches(again).length, 1);
    });

    test('iOS: without a dark color the storyboard keeps the given color', () {
      writeLogo();
      writeBlock('dark.png');
      write('ios/Runner/Base.lproj/LaunchScreen.storyboard', fullStoryboard);

      SplashService.generateNativeSplash(
        'logo.png',
        '#1E1E2E',
        darkImagePath: 'dark.png',
      );

      final updated = read('ios/Runner/Base.lproj/LaunchScreen.storyboard');
      expect(updated, contains('red="0.11765"'));
      expect(updated, isNot(contains('LaunchBackground')));
      expect(
        dirExists('ios/Runner/Assets.xcassets/LaunchBackground.colorset'),
        isFalse,
      );
    });

    test('iOS: a storyboard without constraints keeps working and warns', () {
      writeLogo();
      writeBlock('branding.png', width: 400, height: 160);
      write('ios/Runner/Base.lproj/LaunchScreen.storyboard', storyboard);

      SplashService.generateNativeSplash(
        'logo.png',
        '#1E1E2E',
        brandingImagePath: 'branding.png',
      );

      expect(
        fileExists(
          'ios/Runner/Assets.xcassets/BrandingImage.imageset/BrandingImage.png',
        ),
        isTrue,
      );
      final updated = read('ios/Runner/Base.lproj/LaunchScreen.storyboard');
      expect(updated, isNot(contains('image="BrandingImage"')));
      expect(updated, contains('red="0.11765"'));
    });

    // The launch screen flutter_native_splash leaves behind: an opaque
    // full-screen `LaunchBackground` image view that hides the view's own
    // background color.
    const nativeSplashStoryboard = r'''
<document>
  <scenes>
    <scene>
      <view key="view" contentMode="scaleToFill" id="Ze5-6b-2t3">
        <subviews>
          <imageView clipsSubviews="YES" userInteractionEnabled="NO" contentMode="scaleToFill" image="LaunchBackground" translatesAutoresizingMaskIntoConstraints="NO" id="tWc-Dq-wcI"/>
          <imageView opaque="NO" clipsSubviews="YES" multipleTouchEnabled="YES" contentMode="center" image="LaunchImage" translatesAutoresizingMaskIntoConstraints="NO" id="YRO-k0-Ey4"></imageView>
        </subviews>
        <color key="backgroundColor" red="1" green="1" blue="1" alpha="1" colorSpace="custom" customColorSpace="sRGB"/>
        <constraints>
          <constraint firstItem="YRO-k0-Ey4" firstAttribute="leading" secondItem="Ze5-6b-2t3" secondAttribute="leading" id="3T2-ad-Qdv"/>
          <constraint firstItem="tWc-Dq-wcI" firstAttribute="bottom" secondItem="Ze5-6b-2t3" secondAttribute="bottom" id="RPx-PI-7Xg"/>
          <constraint firstItem="tWc-Dq-wcI" firstAttribute="top" secondItem="Ze5-6b-2t3" secondAttribute="top" id="SdS-ul-q2q"/>
          <constraint firstAttribute="trailing" secondItem="tWc-Dq-wcI" secondAttribute="trailing" id="Swv-Gf-Rwn"/>
          <constraint firstAttribute="trailing" secondItem="YRO-k0-Ey4" secondAttribute="trailing" id="TQA-XW-tRk"/>
          <constraint firstItem="YRO-k0-Ey4" firstAttribute="bottom" secondItem="Ze5-6b-2t3" secondAttribute="bottom" id="duK-uY-Gun"/>
          <constraint firstItem="tWc-Dq-wcI" firstAttribute="leading" secondItem="Ze5-6b-2t3" secondAttribute="leading" id="kV7-tw-vXt"/>
          <constraint firstItem="YRO-k0-Ey4" firstAttribute="top" secondItem="Ze5-6b-2t3" secondAttribute="top" id="xPn-NY-SIU"/>
        </constraints>
      </view>
    </scene>
  </scenes>
  <resources>
    <image name="LaunchImage" width="1152" height="1152"/>
    <image name="LaunchBackground" width="1" height="1"/>
  </resources>
</document>
''';

    void writeNativeSplashLeftovers() {
      write(
        'ios/Runner/Base.lproj/LaunchScreen.storyboard',
        nativeSplashStoryboard,
      );
      const set = 'ios/Runner/Assets.xcassets/LaunchBackground.imageset';
      write('$set/Contents.json', '{}');
      write('$set/background.png', 'old 1x1 background');
      write('$set/darkbackground.png', 'old 1x1 dark background');
    }

    test('iOS: flutter_native_splash leftovers no longer cover the color', () {
      writeLogo();
      writeNativeSplashLeftovers();

      void run() => SplashService.generateNativeSplash(
        'logo.png',
        '#0F0F0F',
        darkHexColor: '#0F0F0F',
      );
      run();

      final updated = read('ios/Runner/Base.lproj/LaunchScreen.storyboard');
      expect(updated, isNot(contains('image="LaunchBackground"')));
      expect(updated, isNot(contains('<image name="LaunchBackground"')));
      expect(updated, isNot(contains('tWc-Dq-wcI')));
      expect(
        dirExists('ios/Runner/Assets.xcassets/LaunchBackground.imageset'),
        isFalse,
      );

      // The logo view and its constraints are kept.
      expect(updated, contains('image="LaunchImage"'));
      expect('YRO-k0-Ey4'.allMatches(updated).length, 5);

      // The background now comes from the view color.
      expect(
        updated,
        contains('<color key="backgroundColor" name="LaunchBackground"/>'),
      );
      expect(updated, contains('<namedColor name="LaunchBackground">'));
      expect(
        fileExists(
          'ios/Runner/Assets.xcassets/LaunchBackground.colorset/Contents.json',
        ),
        isTrue,
      );

      // A second run changes nothing.
      run();
      expect(read('ios/Runner/Base.lproj/LaunchScreen.storyboard'), updated);
    });

    test('iOS: leftovers are removed without a dark color too', () {
      writeLogo();
      writeNativeSplashLeftovers();

      SplashService.generateNativeSplash('logo.png', '#0F0F0F');

      final updated = read('ios/Runner/Base.lproj/LaunchScreen.storyboard');
      expect(updated, isNot(contains('LaunchBackground')));
      expect(updated, contains('red="0.05882" green="0.05882" blue="0.05882"'));
      expect(
        dirExists('ios/Runner/Assets.xcassets/LaunchBackground.imageset'),
        isFalse,
      );
    });

    test('iOS: an unrelated storyboard keeps its image views', () {
      writeLogo();
      write('ios/Runner/Base.lproj/LaunchScreen.storyboard', fullStoryboard);

      SplashService.generateNativeSplash('logo.png', '#1E1E2E');

      final updated = read('ios/Runner/Base.lproj/LaunchScreen.storyboard');
      expect(updated, contains('image="LaunchImage"'));
      expect(updated, contains('red="0.11765"'));
    });

    test('Web: overlay with dark mode is injected once and is replaceable', () {
      writeLogo();
      writeBlock('dark.png');
      write(
        'web/index.html',
        '<!DOCTYPE html>\n<html>\n<head>\n  <title>app</title>\n</head>\n'
            '<body class="x" data-a="1">\n'
            '  <script src="flutter_bootstrap.js" async></script>\n'
            '</body>\n</html>\n',
      );

      void run({String color = '#112233'}) =>
          SplashService.generateNativeSplash(
            'logo.png',
            color,
            darkImagePath: 'dark.png',
            darkHexColor: '#000000',
          );

      run();
      final html = read('web/index.html');
      expect(
        html,
        contains(
          '<body class="x" data-a="1">\n  <!-- rebrand_kit:splash-body:start -->',
        ),
      );
      expect(html, contains('background-color: #112233'));
      expect(html, contains('@media (prefers-color-scheme: dark)'));
      expect(html, contains('#splash-screen { background-color: #000000; }'));
      expect(html, contains('pointer-events: none'));
      expect(html, contains('flutter-first-frame'));
      expect(html, contains('splash/splash-dark.png'));
      expect(fileExists('web/splash/splash.png'), isTrue);
      expect(fileExists('web/splash/splash-dark.png'), isTrue);
      expect(fileExists('web/splash/branding.png'), isFalse);

      // Same input: identical result. New color: replaced, not duplicated.
      run();
      expect(read('web/index.html'), html);
      run(color: '#445566');
      final changed = read('web/index.html');
      expect(changed, contains('background-color: #445566'));
      expect(changed, isNot(contains('#112233')));
      expect('id="splash-screen"'.allMatches(changed).length, 1);
    });

    test('Web: a page without head or body is left alone', () {
      writeLogo();
      write('web/index.html', '<html></html>');
      expect(
        SplashService.generateNativeSplash('logo.png', '#FFFFFF'),
        isEmpty,
      );
      expect(read('web/index.html'), '<html></html>');
    });

    test('branding dark image without a branding image is ignored', () {
      writeLogo();
      writeBlock('branding.png', width: 400, height: 160);
      write('android/app/src/main/AndroidManifest.xml', _manifest);

      SplashService.generateNativeSplash(
        'logo.png',
        '#FFFFFF',
        brandingDarkImagePath: 'branding.png',
      );
      expect(
        fileExists(
          'android/app/src/main/res/drawable-mdpi/splash_branding_dark.png',
        ),
        isFalse,
      );
    });

    test(
      'Android: removing dark and branding options cleans up references',
      () {
        writeLogo();
        writeBlock('dark.png');
        writeBlock('branding.png', width: 400, height: 160);
        const res = 'android/app/src/main/res';
        write('android/app/src/main/AndroidManifest.xml', _manifest);

        SplashService.generateNativeSplash(
          'logo.png',
          '#FFFFFF',
          darkImagePath: 'dark.png',
          darkHexColor: '#101010',
          brandingImagePath: 'branding.png',
        );
        SplashService.generateNativeSplash('logo.png', '#FFFFFF');

        expect(fileExists('$res/drawable-mdpi/splash_logo_dark.png'), isFalse);
        expect(fileExists('$res/drawable-mdpi/splash_branding.png'), isFalse);
        expect(
          fileExists('$res/drawable-night/launch_background.xml'),
          isFalse,
        );
        expect(
          read('$res/values-night/colors.xml'),
          isNot(contains('splash_color')),
        );
        expect(
          read('$res/values-v31/styles.xml'),
          isNot(contains('BrandingImage')),
        );
        final night = read('$res/values-night-v31/styles.xml');
        expect(night, isNot(contains('splash_logo_dark')));
        expect(night, isNot(contains('BrandingImage')));
      },
    );

    test('does nothing without android/ or ios/', () {
      writeLogo();
      expect(
        SplashService.generateNativeSplash('logo.png', '#FFFFFF'),
        isEmpty,
      );
      expect(dirExists('android'), isFalse);
      expect(dirExists('ios'), isFalse);
    });
  });
  group('Linux window icon', () {
    const activate = r'''
static void my_application_activate(GApplication* application) {
  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));
  gtk_window_set_title(window, "app");
  gtk_window_set_default_size(window, 1280, 720);
  gtk_widget_show(GTK_WIDGET(window));
}
''';

    test('is installed by CMake and loaded next to the executable', () {
      writeLogo();
      write('linux/runner/my_application.cc', activate);
      write(
        'linux/CMakeLists.txt',
        'set(INSTALL_BUNDLE_DATA_DIR "x")\n'
            'set(APPLICATION_ID "com.example.app")\n',
      );

      void run() => ImageService.generateLauncherIcons(
        iconPath: 'logo.png',
        bgColorHex: '#FFFFFF',
      );
      run();

      final cc = read('linux/runner/my_application.cc');
      expect(
        cc,
        contains(
          'gtk_window_set_icon_from_file(window, rebrand_icon, nullptr);',
        ),
      );
      expect(cc, contains('"/proc/self/exe"'));
      expect(cc, contains('gtk_window_set_default_size(window, 1280, 720);'));
      expect(
        cc.indexOf('gtk_window_set_icon_from_file'),
        lessThan(cc.indexOf('gtk_window_set_default_size')),
      );

      final cmake = read('linux/CMakeLists.txt');
      expect(cmake, contains('runner/assets/app_icon.png'));
      expect(cmake, contains('INSTALL_BUNDLE_DATA_DIR'));

      // Running again changes nothing.
      run();
      expect(read('linux/runner/my_application.cc'), cc);
      expect(read('linux/CMakeLists.txt'), cmake);
    });
  });

  group('Config and image helpers (1.3.0)', () {
    test('splash dark and branding options are read from rebrand_kit.yaml', () {
      write('rebrand_kit.yaml', '''
splash_image: a.png
splash_color: "#111111"
splash_dark_image: d.png
splash_dark_color: "#000000"
splash_branding_image: b.png
splash_branding_dark_image: c.png
''');
      final config = RebrandConfig.load();
      expect(config.splashImage, 'a.png');
      expect(config.splashDarkImage, 'd.png');
      expect(config.splashDarkColor, '#000000');
      expect(config.splashBrandingImage, 'b.png');
      expect(config.splashBrandingDarkImage, 'c.png');
    });

    test('trimTransparent crops empty margins and keeps other images', () {
      final image = img.Image(width: 100, height: 100, numChannels: 4);
      for (int y = 40; y < 60; y++) {
        for (int x = 30; x < 40; x++) {
          image.setPixelRgba(x, y, 255, 0, 0, 255);
        }
      }
      final trimmed = ImageUtils.trimTransparent(image);
      expect(trimmed.width, 10);
      expect(trimmed.height, 20);

      final empty = img.Image(width: 8, height: 8, numChannels: 4);
      expect(ImageUtils.trimTransparent(empty).width, 8);
    });

    test('fitDiagonal keeps the aspect ratio', () {
      final source = img.Image(width: 200, height: 100, numChannels: 4);
      final fitted = ImageUtils.fitDiagonal(source, 100);
      expect(fitted.width, inInclusiveRange(88, 90));
      expect(fitted.height, inInclusiveRange(44, 46));
    });
  });

  group('Dark logo handling', () {
    final darkCanvas = img.ColorRgb8(26, 26, 26);
    final lightCanvas = img.ColorRgb8(255, 255, 255);

    /// A 4x1 image: navy, orange, gray, black (all opaque).
    img.Image mixedLogo() => img.Image(width: 4, height: 1, numChannels: 4)
      ..setPixelRgba(0, 0, 26, 47, 100, 255)
      ..setPixelRgba(1, 0, 255, 130, 0, 255)
      ..setPixelRgba(2, 0, 128, 128, 128, 255)
      ..setPixelRgba(3, 0, 0, 0, 0, 255);

    /// [mixedLogo] plus one transparent pixel, so it is not opaque.
    img.Image transparentMixedLogo() {
      final image = img.Image(width: 5, height: 1, numChannels: 4);
      final mixed = mixedLogo();
      for (int x = 0; x < 4; x++) {
        final p = mixed.getPixel(x, 0);
        image.setPixelRgba(x, 0, p.r.toInt(), p.g.toInt(), p.b.toInt(), 255);
      }
      return image;
    }

    test('parse: default, case-insensitive and invalid values', () {
      expect(DarkLogoStyle.parse(null), DarkLogoStyle.auto);
      expect(DarkLogoStyle.parse('White'), DarkLogoStyle.white);
      expect(DarkLogoStyle.parse(' keep '), DarkLogoStyle.keep);
      expect(() => DarkLogoStyle.parse('blue'), throwsException);
    });

    test('auto: lifts navy, inverts black, keeps orange and gray', () {
      final logo = transparentMixedLogo();
      final result = DarkLogo.adapt(logo, darkCanvas, DarkLogoStyle.auto);

      expect(identical(result, logo), isFalse);
      final navy = result.getPixel(0, 0);
      expect(navy.b, greaterThan(100));
      expect(navy.b, greaterThan(navy.r));
      final orange = result.getPixel(1, 0);
      expect([orange.r, orange.g, orange.b], [255, 130, 0]);
      final gray = result.getPixel(2, 0);
      expect([gray.r, gray.g, gray.b], [128, 128, 128]);
      expect(result.getPixel(3, 0).r, 255);
      // The input is not modified.
      expect(logo.getPixel(3, 0).r, 0);
    });

    test('auto: a logo that is already visible is returned as it is', () {
      writeDiscLogo(255, 255, 255);
      final white = ImageUtils.loadAndValidateIcon('logo.png');
      expect(
        identical(DarkLogo.adapt(white, darkCanvas, DarkLogoStyle.auto), white),
        isTrue,
      );
      writeDiscLogo(220, 20, 60);
      final crimson = ImageUtils.loadAndValidateIcon('logo.png');
      expect(
        identical(
          DarkLogo.adapt(crimson, darkCanvas, DarkLogoStyle.auto),
          crimson,
        ),
        isTrue,
      );
    });

    test('auto: a mostly black logo is inverted, detail included', () {
      final logo = img.Image(width: 10, height: 1, numChannels: 4);
      for (int x = 0; x < 9; x++) {
        logo.setPixelRgba(x, 0, 0, 0, 0, 255);
      }
      logo.setPixelRgba(9, 0, 255, 255, 255, 255);
      final result = DarkLogo.adapt(logo, darkCanvas, DarkLogoStyle.auto);
      expect(result.getPixel(0, 0).r, 255);
      expect(result.getPixel(9, 0).r, 0);
    });

    test('auto on a light canvas darkens instead of lightening', () {
      final logo = img.Image(width: 2, height: 1, numChannels: 4)
        ..setPixelRgba(0, 0, 255, 255, 120, 255)
        ..setPixelRgba(1, 0, 255, 255, 255, 255);
      final result = DarkLogo.adapt(logo, lightCanvas, DarkLogoStyle.auto);
      expect(identical(result, logo), isFalse);
      expect(result.getPixel(0, 0).b, lessThan(120));
      expect(result.getPixel(0, 0).r, greaterThan(100));
    });

    test('keep returns the same instance', () {
      writeDiscLogo(0, 0, 0);
      final black = ImageUtils.loadAndValidateIcon('logo.png');
      expect(
        identical(DarkLogo.adapt(black, darkCanvas, DarkLogoStyle.keep), black),
        isTrue,
      );
    });

    test('white: silhouette with alpha kept, black on a light canvas', () {
      final logo = img.Image(width: 3, height: 1, numChannels: 4)
        ..setPixelRgba(0, 0, 26, 47, 100, 255)
        ..setPixelRgba(1, 0, 255, 130, 0, 120)
        ..setPixelRgba(2, 0, 0, 0, 0, 0);
      final onDark = DarkLogo.adapt(logo, darkCanvas, DarkLogoStyle.white);
      expect(onDark.getPixel(0, 0).r, 255);
      expect(onDark.getPixel(1, 0).b, 255);
      expect(onDark.getPixel(1, 0).a, 120);
      expect(onDark.getPixel(2, 0).a, 0);

      final onLight = DarkLogo.adapt(logo, lightCanvas, DarkLogoStyle.white);
      expect(onLight.getPixel(0, 0).r, 0);
      expect(onLight.getPixel(1, 0).a, 120);
    });

    test('white: an opaque logo falls back to auto', () {
      final result = DarkLogo.adapt(
        mixedLogo(),
        darkCanvas,
        DarkLogoStyle.white,
      );
      final orange = result.getPixel(1, 0);
      expect([orange.r, orange.g, orange.b], [255, 130, 0]);
    });

    test('config: dark_logo_style and launcher_icon_dark_image are read', () {
      write(
        'rebrand_kit.yaml',
        'launcher_icon: a.png\n'
            'launcher_icon_dark_image: d.png\n'
            'dark_logo_style: White\n',
      );
      final config = RebrandConfig.load();
      expect(config.launcherIconDarkImage, 'd.png');
      expect(config.darkLogoStyle, DarkLogoStyle.white);

      write('rebrand_kit.yaml', 'launcher_icon: a.png\n');
      final defaults = RebrandConfig.load();
      expect(defaults.launcherIconDarkImage, isNull);
      expect(defaults.darkLogoStyle, DarkLogoStyle.auto);
    });

    group('iOS Dark icon', () {
      const dir = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';

      void run({String? darkIconPath, DarkLogoStyle? style}) {
        Directory('ios').createSync();
        ImageService.generateLauncherIcons(
          iconPath: 'logo.png',
          bgColorHex: '#FFFFFF',
          darkIconPath: darkIconPath,
          darkLogoStyle: style ?? DarkLogoStyle.auto,
        );
      }

      test('launcher_icon_dark_image is used as given', () {
        // The main logo is crimson; the dark image is black on purpose and
        // must not be adapted.
        writeDiscLogo(0, 0, 0);
        File('logo.png').copySync('mine.png');
        writeDiscLogo(220, 20, 60);
        run(darkIconPath: 'mine.png');
        final dark = decode('$dir/Icon-App-Dark-1024x1024@1x.png');
        expect(dark.getPixel(512, 512).r, lessThan(10));
        expect(dark.getPixel(5, 5).r, 26);
      });

      test('keep leaves a black logo black', () {
        writeDiscLogo(0, 0, 0);
        run(style: DarkLogoStyle.keep);
        final dark = decode('$dir/Icon-App-Dark-1024x1024@1x.png');
        expect(dark.getPixel(512, 512).r, lessThan(10));
      });

      test('white turns a crimson logo white', () {
        writeDiscLogo(220, 20, 60);
        run(style: DarkLogoStyle.white);
        final dark = decode('$dir/Icon-App-Dark-1024x1024@1x.png');
        expect(dark.getPixel(512, 512).r, greaterThan(245));
        expect(dark.getPixel(512, 512).g, greaterThan(245));
        final light = decode('$dir/Icon-App-1024x1024@1x.png');
        expect(light.getPixel(512, 512).g, lessThan(60));
      });
    });

    group('dark splash', () {
      const res = 'android/app/src/main/res';

      void androidOnly() =>
          write('android/app/src/main/AndroidManifest.xml', _manifest);

      test('a black logo gets a light dark-mode logo', () {
        writeDiscLogo(0, 0, 0);
        androidOnly();
        SplashService.generateNativeSplash(
          'logo.png',
          '#FFFFFF',
          darkHexColor: '#101010',
        );
        final dark = decode('$res/drawable-xxxhdpi/splash_logo_dark.png');
        expect(dark.getPixel(576, 576).r, greaterThan(230));
        final light = decode('$res/drawable-xxxhdpi/splash_logo.png');
        expect(light.getPixel(576, 576).r, lessThan(10));
      });

      test('keep writes no separate dark logo, nor does a missing color', () {
        writeDiscLogo(0, 0, 0);
        androidOnly();
        SplashService.generateNativeSplash(
          'logo.png',
          '#FFFFFF',
          darkHexColor: '#101010',
          darkLogoStyle: DarkLogoStyle.keep,
        );
        expect(fileExists('$res/drawable-mdpi/splash_logo_dark.png'), isFalse);

        SplashService.generateNativeSplash('logo.png', '#FFFFFF');
        expect(fileExists('$res/drawable-mdpi/splash_logo_dark.png'), isFalse);
      });

      test('splash_dark_image is used as given', () {
        writeDiscLogo(0, 0, 0);
        File('logo.png').copySync('mine.png');
        androidOnly();
        SplashService.generateNativeSplash(
          'logo.png',
          '#FFFFFF',
          darkImagePath: 'mine.png',
          darkHexColor: '#101010',
        );
        final dark = decode('$res/drawable-xxxhdpi/splash_logo_dark.png');
        expect(dark.getPixel(576, 576).r, lessThan(10));
      });
    });
  });

  group('Full-bleed padding (iOS, macOS)', () {
    /// Bounding box (minX, minY, maxX, maxY) of visible pixels.
    List<int> bounds(img.Image image) {
      var minX = image.width, minY = image.height, maxX = -1, maxY = -1;
      for (int y = 0; y < image.height; y++) {
        for (int x = 0; x < image.width; x++) {
          if (image.getPixel(x, y).a > 8) {
            minX = math.min(minX, x);
            minY = math.min(minY, y);
            maxX = math.max(maxX, x);
            maxY = math.max(maxY, y);
          }
        }
      }
      return [minX, minY, maxX, maxY];
    }

    img.Image logoWithMargin(int left, int top, int w, int h) {
      final image = img.Image(width: 200, height: 200, numChannels: 4);
      for (int y = top; y < top + h; y++) {
        for (int x = left; x < left + w; x++) {
          image.setPixelRgba(x, y, 30, 144, 255, 255);
        }
      }
      return image;
    }

    test('a logo touching the edge gets 10% padding on the long side', () {
      final result = ImageUtils.padForFullBleed(
        logoWithMargin(0, 50, 200, 100),
      );
      final b = bounds(result);
      expect(result.width, 200);
      expect(b[0], inInclusiveRange(19, 21));
      expect(b[2], inInclusiveRange(178, 180));
      // Centered vertically.
      expect((b[1] + b[3]) / 2, closeTo(100, 1.5));
    });

    test('an already padded logo ends up with the same padding', () {
      final result = ImageUtils.padForFullBleed(logoWithMargin(60, 60, 80, 80));
      final b = bounds(result);
      expect(b[0], inInclusiveRange(19, 21));
      expect(b[2], inInclusiveRange(178, 180));
    });

    test('an opaque logo is returned unchanged', () {
      final opaque = img.Image(width: 64, height: 64, numChannels: 4);
      img.fill(opaque, color: img.ColorRgba8(10, 20, 30, 255));
      expect(identical(ImageUtils.padForFullBleed(opaque), opaque), isTrue);
    });

    test('a blank transparent image is returned unchanged', () {
      final blank = img.Image(width: 64, height: 64, numChannels: 4);
      expect(identical(ImageUtils.padForFullBleed(blank), blank), isTrue);
    });

    test('iOS and macOS icons are padded, Android is not', () {
      // writeDiscLogo: disc radius 85 of 256 (66% wide) -> 80% after padding.
      writeDiscLogo(220, 20, 60);
      write('android/app/src/main/AndroidManifest.xml', _manifest);
      Directory('ios').createSync();
      Directory('macos').createSync();
      ImageService.generateLauncherIcons(
        iconPath: 'logo.png',
        bgColorHex: '#FFFFFF',
      );
      int redRunAtMiddleRow(img.Image image) {
        final y = image.height ~/ 2;
        var first = -1, last = -1;
        for (int x = 0; x < image.width; x++) {
          if (image.getPixel(x, y).g < 100) {
            if (first < 0) first = x;
            last = x;
          }
        }
        return last - first + 1;
      }

      final ios = decode(
        'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png',
      );
      final mac = decode(
        'macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_1024.png',
      );
      expect(redRunAtMiddleRow(ios), inInclusiveRange(810, 830));
      expect(redRunAtMiddleRow(mac), inInclusiveRange(810, 830));
    });
  });
}
