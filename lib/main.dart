import 'package:material_ui/material_ui.dart';

import 'account_views.dart';
import 'portrait_stage.dart';
import 'conversation.dart';
import 'design.dart';
import 'learning.dart';
import 'tutor.dart';

part 'landing.dart';

void main() => runApp(const AgoraApp());

class AgoraApp extends StatefulWidget {
  const AgoraApp({super.key, this.catalog});
  final Future<Casebook>? catalog;

  @override
  State<AgoraApp> createState() => _AgoraAppState();
}

class _AgoraAppState extends State<AgoraApp> {
  late Future<Casebook> _catalog = _load();
  final _client = TutorClient();
  bool _dark = false;
  LandingEntry? _pending;

  Future<void> _login(BuildContext context, LandingEntry? destination) async {
    _pending = destination;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => AccountPage(client: _client)),
    );
    if (!_client.signedIn) _pending = null;
  }

  Future<Casebook> _load() async {
    await _client.initialize();
    return widget.catalog ?? Casebook.load();
  }

  @override
  void initState() {
    super.initState();
    _client.addListener(_onSession);
  }

  void _onSession() => setState(() {});

  @override
  void dispose() {
    _client.removeListener(_onSession);
    _client.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    key: ValueKey(_client.signedIn),
    title: 'Menthia',
    debugShowCheckedModeBanner: false,
    theme: agoraTheme(Brightness.light),
    darkTheme: agoraTheme(Brightness.dark),
    themeMode: _dark ? ThemeMode.dark : ThemeMode.light,
    locale: const Locale('es'),
    supportedLocales: const [Locale('es')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: FutureBuilder<Casebook>(
      future: _catalog,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Scaffold(
            body: Center(
              child: FilledButton.icon(
                icon: const Icon(Icons.refresh),
                label: const Text('Volver a cargar los casos'),
                onPressed: () => setState(() => _catalog = _load()),
              ),
            ),
          );
        }
        final catalog = snapshot.data;
        if (catalog == null) {
          return const Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  MenthiaMark(size: 56),
                  SizedBox(height: 20),
                  CircularProgressIndicator(),
                ],
              ),
            ),
          );
        }
        return Library(
          catalog: catalog,
          client: _client,
          onTheme: () => setState(() => _dark = !_dark),
          onLogin: _login,
          initialEntry: _client.signedIn ? _pending : null,
          onInitialEntryOpened: () => _pending = null,
        );
      },
    ),
  );
}
