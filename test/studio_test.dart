import 'package:agora_socratica/circuit_lines.dart';
import 'package:agora_socratica/conversation.dart';
import 'package:agora_socratica/learning.dart';
import 'package:agora_socratica/tutor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

class _ScopedClient extends TutorClient {
  _ScopedClient(this.scope);
  final String scope;

  @override
  Future<String> learningScope() async => scope;
}

void main() {
  setUp(() {
    final old = SharedPreferencesAsyncPlatform.instance;
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = old);
  });

  test('separa cuadernos y mapas de cuentas distintas', () async {
    final first = _ScopedClient('account:x');
    final second = _ScopedClient('account:x.other');
    addTearDown(first.close);
    addTearDown(second.close);
    final other = LearningStore(second);
    await other.saveNote((
      id: '1', title: 'Tema', caseId: 'libre', conversationId: null,
      conclusion: 'Otra cuenta', change: '', question: '',
    ));
    await other.savePin('same', (kind: ArgumentKind.claim, source: 2, quote: 'Otra cuenta'));
    final own = LearningStore(first);
    expect(await own.notes(), isEmpty);
    expect(await own.pins('same'), isEmpty);
    expect((await other.notes()).single.conclusion, 'Otra cuenta');
    expect((await other.pins('same')).single.source, 2);
  });

  testWidgets('escenario de voz, acción rápida y enlace desde el mapa', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final catalog = (await tester.runAsync(Casebook.load))!;
    final client = TutorClient();
    addTearDown(client.close);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(420, 900),
            disableAnimations: true,
          ),
          child: Conversation(
            studyCase: catalog.free,
            stages: catalog.stages,
            client: client,
            startInVoiceMode: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CircuitLines), findsOneWidget);
    expect(find.text('Ver conversación'), findsOneWidget);
    await tester.tap(find.byTooltip('Volver al chat'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Abrir escenario de voz'), findsOneWidget);
    await tester.tap(find.byTooltip('Desactivar lectura automática'));
    await tester.pumpAndSettle();
    final initialPin = find.byTooltip('Añadir al mapa').first;
    await tester.ensureVisible(initialPin);
    await tester.tap(initialPin);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Afirmación'));
    await tester.pumpAndSettle();
    final example = find.text('Dame un ejemplo').first;
    await tester.ensureVisible(example);
    await tester.tap(example);
    await tester.pumpAndSettle();
    expect(find.text('Analizar · 2 de 6'), findsOneWidget);
    await tester.tap(find.byTooltip('Mapa de argumentos'));
    await tester.pumpAndSettle();
    expect(find.text('Mapa de argumentos'), findsOneWidget);
    final source = find.text(catalog.free.questions.first).last;
    await tester.tap(source);
    await tester.pumpAndSettle();
    expect(find.text('Mapa de argumentos'), findsNothing);
    expect(
      find.text(catalog.free.questions.first).hitTestable(),
      findsOneWidget,
    );
  });

  testWidgets('guarda y reabre una conclusión con su pregunta pendiente', (
    tester,
  ) async {
    final client = TutorClient();
    addTearDown(client.close);
    final book = LearningStore(client);
    LearningNote? resumed;
    await tester.pumpWidget(
      MaterialApp(
        home: LearningBookPage(
          store: book,
          onResume: (note) async => resumed = note,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('primera conclusión'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<bool>(
                context: context,
                builder: (_) => NoteEditor(
                  question: '¿Qué dato falta?',
                  onSave: (conclusion, change, question) => book.saveNote((
                    id: '1',
                    title: 'Exploración libre',
                    caseId: 'libre',
                    conversationId: null,
                    conclusion: conclusion,
                    change: change,
                    question: question,
                  )),
                ),
              ),
              child: const Text('Abrir editor'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir editor'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).at(0),
      'Necesito una comparación.',
    );
    await tester.enterText(
      find.byType(TextField).at(1),
      'Ahora separo hechos de hipótesis.',
    );
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(
      MaterialApp(
        home: LearningBookPage(
          store: LearningStore(client),
          onResume: (note) async => resumed = note,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Necesito una comparación.'), findsOneWidget);
    expect(find.text('Ahora separo hechos de hipótesis.'), findsOneWidget);
    await tester.tap(find.text('Retomar práctica'));
    await tester.pumpAndSettle();
    expect(resumed?.question, '¿Qué dato falta?');
  });
}
