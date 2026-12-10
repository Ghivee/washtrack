// Membuat ikon peluncur dari maskot: flutter test tool/make_icons_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:washtrack/theme.dart';
import 'package:washtrack/ui.dart';

void main() {
  testWidgets('ikon peluncur', (tester) async {
    const densities = {'mdpi': 1.0, 'hdpi': 1.5, 'xhdpi': 2.0, 'xxhdpi': 3.0, 'xxxhdpi': 4.0};
    const res = 'android/app/src/main/res';

    Future<void> render(String path, double canvas, double mascot, double scale, Color bg, double radius) async {
      final key = GlobalKey();
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: RepaintBoundary(
              key: key,
              child: Container(
                width: canvas,
                height: canvas,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(radius)),
                child: Mascot(size: mascot),
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(() async {
        final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: scale);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        File(path)
          ..parent.createSync(recursive: true)
          ..writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }

    for (final e in densities.entries) {
      await render('$res/mipmap-${e.key}/ic_launcher.png', 48, 36, e.value, AppColors.plum, 11);
      await render('$res/mipmap-${e.key}/ic_launcher_foreground.png', 108, 60, e.value, Colors.transparent, 0);
    }
  });
}
