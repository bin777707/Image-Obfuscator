import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/cupertino.dart'
    show CupertinoPageTransitionsBuilder, CupertinoSwitch;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'core/models.dart';
import 'core/notices.dart';

// Presentation and the session share a library so feature files can use private helpers.
part 'app/studio.dart';
part 'ui/controls.dart';
part 'ui/layout.dart';
part 'app/navigation.dart';
part 'ui/motion.dart';

// Feature pages. Keep reusable controls in ui/ and platform-free value types in core/.
part 'features/editor/editor_page.dart';
part 'features/editor/media_tray.dart';
part 'features/editor/step_composer.dart';
part 'features/editor/operation_editor.dart';
part 'features/history/history_page.dart';
part 'features/history/playback.dart';
part 'features/export/export_sheet.dart';
part 'features/reader/reader_page.dart';
part 'features/reader/comic_view.dart';
part 'features/reader/zoom_page.dart';
part 'features/queue/queue_strip.dart';
part 'features/queue/organizer.dart';
part 'features/trial/trial.dart';
part 'features/about/about_page.dart';
part 'features/about/licenses.dart';

const appVersion = '2.1.2';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  PaintingBinding.instance.imageCache.maximumSizeBytes = 30 << 20;
  PaintingBinding.instance.imageCache.maximumSize = 100;
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  runApp(ShuffleStudio(store: Studio()));
}

class ShuffleStudio extends StatefulWidget {
  const ShuffleStudio({super.key, required this.store});
  final Studio store;
  @override
  State<ShuffleStudio> createState() => _ShuffleStudioState();
}

class _ShuffleStudioState extends State<ShuffleStudio>
    with WidgetsBindingObserver {
  @override
  void didHaveMemoryPressure() => store.notices.trim();

  Studio get store => widget.store;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) store.boot();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    store.dispose();
    super.dispose();
  }

  ThemeData theme(bool dark) {
    final colors =
        ColorScheme.fromSeed(
          seedColor: const Color(0xff5d52ee),
          brightness: dark ? Brightness.dark : Brightness.light,
        ).copyWith(
          primary: dark ? const Color(0xffb8b2ff) : const Color(0xff5144df),
        );
    return ThemeData(
      useMaterial3: false,
      colorScheme: colors,
      brightness: colors.brightness,
      scaffoldBackgroundColor: dark
          ? const Color(0xff11131c)
          : const Color(0xfff6f7fb),
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      dividerColor: Colors.transparent,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
      visualDensity: VisualDensity.standard,
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => MaterialApp(
      navigatorKey: store.nav,
      scaffoldMessengerKey: store.toasts,
      debugShowCheckedModeBanner: false,
      title: '图片混淆',
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('zh', 'CN')],
      locale: const Locale('zh', 'CN'),
      theme: theme(false),
      darkTheme: theme(true),
      themeMode: store.theme,
      builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(
          textScaler: MediaQuery.textScalerOf(
            c,
          ).clamp(minScaleFactor: .92, maxScaleFactor: 1.35),
        ),
        child: Stack(
          children: [
            Positioned.fill(child: child!),
            WorkOverlay(store: store),
          ],
        ),
      ),
      home: HomeDesk(store: store),
    ),
  );
}

class HomeDesk extends StatelessWidget {
  const HomeDesk({super.key, required this.store});
  final Studio store;
  @override
  Widget build(BuildContext c) {
    final rail = MediaQuery.sizeOf(c).width > 680;
    final page = switch (store.tab) {
      0 => EditHome(store: store),
      1 => ReadHome(store: store),
      2 => HistoryHome(store: store),
      _ => AboutHome(store: store),
    };
    final body = SafeArea(
      bottom: false,
      child: Column(
        children: [
          Header(store: store),
          Expanded(
            child: PageArrival(key: ValueKey(store.tab), child: page),
          ),
        ],
      ),
    );
    final bar = StudioNav(store: store, rail: rail);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: barStyle(c.night),
      child: ValueListenableBuilder<Busy?>(
        valueListenable: store.busy,
        builder: (context, work, _) => PopScope(
          canPop: work == null && store.tab == 0,
          onPopInvokedWithResult: (popped, _) {
            if (popped) return;
            if (work != null) {
              store.cancel();
            } else {
              store.switchTo(0);
            }
          },
          child: Scaffold(
            body: rail
                ? Row(
                    children: [
                      bar,
                      Expanded(child: body),
                    ],
                  )
                : body,
            bottomNavigationBar: rail ? null : bar,
          ),
        ),
      ),
    );
  }
}
