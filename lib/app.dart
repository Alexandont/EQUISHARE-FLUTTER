import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'contenedor.dart';
import 'ui/raiz/raiz_page.dart';
import 'ui/tema.dart';

class EquishareApp extends StatefulWidget {
  const EquishareApp({super.key, required this.contenedor});

  final Contenedor contenedor;

  @override
  State<EquishareApp> createState() => _EquishareAppState();
}

class _EquishareAppState extends State<EquishareApp> with WidgetsBindingObserver {
  Contenedor get contenedor => widget.contenedor;
  Timer? timer;
  StreamSubscription<bool>? red;
  bool activo = true;

  @override
  void initState() {
    super.initState();
    if (contenedor.pendientes == null) return;
    WidgetsBinding.instance.addObserver(this);
    timer = Timer.periodic(const Duration(seconds: 45), (_) => intentar());
    red = contenedor.red.enLinea.listen((enLinea) { if (enLinea) intentar(); });
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) intentar(); });
  }

  void intentar() {
    if (activo) contenedor.pendientes?.sincronizar();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    activo = state == AppLifecycleState.resumed;
    if (activo) intentar();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    red?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Provider<Contenedor>.value(
      value: contenedor,
      child: MaterialApp(
        title: 'EQUISHARE',
        debugShowCheckedModeBanner: false,
        theme: temaClaro(),
        darkTheme: temaOscuro(),
        locale: const Locale('es'),
        supportedLocales: const [Locale('es'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const RaizPage(),
      ),
    );
  }
}
