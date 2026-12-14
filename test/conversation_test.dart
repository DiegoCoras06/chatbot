import 'package:agora_socratica/avatar.dart';
import 'package:agora_socratica/main.dart';
import 'package:agora_socratica/portrait_stage.dart';
import 'package:agora_socratica/tutor.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUp(() {
    final dispatcher =
        TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher;
    dispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(dispatcher.clearAccessibilityFeaturesTestValue);
  });

  testWidgets('abre un caso, envía una idea y recibe una repregunta', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final catalog = await tester.runAsync(Casebook.load);
    await tester.pumpWidget(AgoraApp(catalog: Future.value(catalog!)));
    await tester.pumpAndSettle();
    expect(find.text('Casos de práctica'), findsOneWidget);
    expect(find.byType(PortraitStage), findsOneWidget);
    await tester.tap(find.byTooltip('Cambiar a tema oscuro'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Cambiar a tema claro'), findsOneWidget);
    final firstCase = find.text('El laboratorio no imprime');
    await tester.ensureVisible(firstCase);
    await tester.tap(firstCase);
    await tester.pumpAndSettle();
    expect(
      find.text(
        '¿Qué problema describirías usando solamente los hechos del reporte?',
      ),
      findsOneWidget,
    );
    expect(find.byType(SocratesStage), findsOneWidget);
    expect(find.byTooltip('Escuchar a la mentora'), findsOneWidget);
    final starter = find.text(
      '¿Qué hechos del caso conviene identificar primero?',
    );
    await tester.ensureVisible(starter);
    await tester.tap(starter);
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '¿Qué hechos del caso conviene identificar primero?',
    );
    expect(find.text('Interpretar · 1 de 6'), findsOneWidget);
    await tester.tap(find.byTooltip('Activar lectura automática'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Desactivar lectura automática'), findsOneWidget);
    await tester.tap(find.byTooltip('Desactivar lectura automática'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField),
      'Tres equipos tuvieron problemas de impresión.',
    );
    await tester.pump();
    await tester.tap(find.byTooltip('Enviar mensaje'));
    await tester.pumpAndSettle();
    expect(find.text('Analizar · 2 de 6'), findsOneWidget);
    await tester.tap(find.text('Resumen'));
    await tester.pumpAndSettle();
    expect(find.text('Resumen de la sesión'), findsOneWidget);
    expect(find.text('Última intervención de Menthia'), findsOneWidget);
    final next = find.text('Usar esta pregunta');
    await tester.ensureVisible(next);
    await tester.tap(next);
    await tester.pumpAndSettle();
    final draft = tester.widget<TextField>(find.byType(TextField)).controller!;
    expect(draft.text, '¿Qué evidencia me ayudaría a revisar mi conclusión?');
    const micChannel = MethodChannel('plugin.csdcorp.com/speech_to_text');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var attempts = 0;
    messenger.setMockMethodCallHandler(micChannel, (call) async {
      if (call.method == 'initialize') attempts++;
      return false;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(micChannel, null));
    final mic = find.byTooltip('Dictar con el micrófono');
    await tester.ensureVisible(mic);
    await tester.tap(mic);
    await tester.pumpAndSettle();
    expect(attempts, 1);
    expect(find.text('Reintentar micrófono'), findsOneWidget);
    expect(draft.text, '¿Qué evidencia me ayudaría a revisar mi conclusión?');
    expect(
      find.text('Tres equipos tuvieron problemas de impresión.'),
      findsOneWidget,
    );
    expect(
      find.text(
        '¿Qué dato del reporte conviene comprobar primero para precisar el alcance?',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Una pista'));
    await tester.pumpAndSettle();
    expect(
      find.text('¿Qué dato podrías comprobar antes de decidir?'),
      findsOneWidget,
    );
    expect(find.text('Analizar · 2 de 6'), findsOneWidget);
  });
}
