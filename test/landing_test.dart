import 'package:agora_socratica/main.dart';
import 'package:agora_socratica/portrait_stage.dart';
import 'package:agora_socratica/tutor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _AccountClient extends TutorClient {
  @override
  bool get requiresLogin => true;
}

void main() {
  testWidgets('portada pública, navbar fija, CTA y secuencia de scroll', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 840);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final catalog = (await tester.runAsync(Casebook.load))!;
    final client = _AccountClient();
    addTearDown(client.close);
    StudyCase? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Library(
          catalog: catalog,
          client: client,
          onTheme: () {},
          onLogin: (_, entry) => selected = entry?.studyCase,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final brand = find.byKey(const ValueKey('navigation-home'));
    final brandY = tester.getTopLeft(brand).dy;
    final portrait = find.byType(PortraitStage);
    expect(tester.widget<PortraitStage>(portrait).sequenceFrame, 0);
    await tester.tap(find.text('Empezar por texto'));
    expect(selected, catalog.free);
    await tester.dragFrom(const Offset(1000, 350), const Offset(0, -210));
    await tester.pumpAndSettle();
    expect(
      tester.widget<PortraitStage>(portrait).sequenceFrame,
      greaterThan(0),
    );
    expect(tester.getTopLeft(brand).dy, brandY);
    await tester.tap(find.text('Casos'));
    await tester.pumpAndSettle();
    expect(find.text('Casos de práctica').hitTestable(), findsOneWidget);
    expect(tester.getTopLeft(brand).dy, brandY);
  });
}
