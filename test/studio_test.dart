import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_shuffle/main.dart';
import 'package:image_shuffle/core/models.dart';
import 'package:image_shuffle/core/notices.dart';

part 'support/widget_host.dart';
part 'features/editor_cases.dart';
part 'features/queue_cases.dart';
part 'features/reader_cases.dart';
part 'features/history_export_cases.dart';
part 'features/about_cases.dart';
part 'features/motion_layout_cases.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(assets);
  registerEditorCases();
  registerQueueCases();
  registerReaderCases();
  registerHistoryExportCases();
  registerAboutCases();
  registerMotionLayoutCases();
}
