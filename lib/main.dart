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
    final bg = Color(dark ? 0xff191b1a : 0xfffaf9f7),
        ink = Color(dark ? 0xffe9ebe6 : 0xff242624);
    final scheme = ColorScheme.fromSeed(
      seedColor: ink,
      brightness: dark ? Brightness.dark : Brightness.light,
    ).copyWith(surface: bg, onSurface: ink, primary: ink);
    return ThemeData(
      fontFamily: widget.fontFamily,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: bg,
        modalBarrierColor: Colors.black26,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: theme(false),
    darkTheme: theme(true),
    locale: const Locale('zh', 'CN'),
    supportedLocales: const [Locale('zh', 'CN')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: Calendar(widget.store, widget.now ?? DateTime.now()),
  );
}
