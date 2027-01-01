import 'dart:io';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:path_provider/path_provider.dart';
import 'store.dart';
import 'calendar.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  final dir = await getApplicationSupportDirectory();
  final store = Store(File('${dir.path}/reki.sqlite'));
  await store.init();
  runApp(Reki(store));
}

class Reki extends StatefulWidget {
  final Store store;
  final DateTime? now;
  final String? fontFamily;
  const Reki(this.store, {super.key, this.now, this.fontFamily});
  @override
  State<Reki> createState() => _RekiState();
}

class _RekiState extends State<Reki> {
  late final timer = Timer.periodic(
    const Duration(minutes: 1),
    (_) => setState(() {}),
  );
  @override
  void initState() {
    super.initState();
    timer;
  }

  @override
  void dispose() {
    timer.cancel();
    super.dispose();
  }

  ThemeData theme(bool dark) {
    final bg = Color(dark ? 0xff191b1a : 0xffffffff),
        ink = Color(dark ? 0xffe9ebe6 : 0xff1c1c1e);
    final scheme = ColorScheme.fromSeed(
      seedColor: ink,
      brightness: dark ? Brightness.dark : Brightness.light,
    ).copyWith(surface: bg, onSurface: ink, primary: ink);
    return ThemeData(
      fontFamily: widget.fontFamily,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      canvasColor: bg,
      dialogTheme: DialogThemeData(
        backgroundColor: bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: ink,
          foregroundColor: bg,
          minimumSize: const Size(48, 50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w500,
            letterSpacing: 0,
          ),
        ),
      ),
      listTileTheme: const ListTileThemeData(
        contentPadding: EdgeInsets.symmetric(horizontal: 4),
        horizontalTitleGap: 10,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: bg,
        modalBarrierColor: const Color(0x38000000),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        modalElevation: 0,
        dragHandleColor: const Color(0xffd1d1d6),
        dragHandleSize: const Size(38, 4),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: theme(false),
    themeMode: ThemeMode.light,
    locale: const Locale('zh', 'CN'),
    supportedLocales: const [Locale('zh', 'CN')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: Calendar(widget.store, widget.now ?? DateTime.now()),
  );
}
