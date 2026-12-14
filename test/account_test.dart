import 'dart:convert';

import 'package:agora_socratica/tutor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('acepta el registro HTTP 201 y abre la sesión', () async {
    final client = TutorClient(
      baseUrl: 'https://chat.example.test',
      client: MockClient((request) async {
        if (request.url.path == '/health') {
          return http.Response('{"accounts":true}', 200);
        }
        expect(request.method, 'POST');
        expect(request.url.path, '/v1/signup');
        expect(jsonDecode(request.body)['name'], 'Estudiante');
        return http.Response('{"token":"session-test"}', 201);
      }),
    );
    addTearDown(client.close);

    await client.initialize();
    expect(client.requiresLogin, isTrue);
    expect(
      await client.authenticate(
        'student@example.test',
        'password-test',
        name: 'Estudiante',
      ),
      isTrue,
    );
    expect(client.signedIn, isTrue);
  });

  test('acepta el registro 201 que requiere confirmar el correo', () async {
    final client = TutorClient(
      baseUrl: 'https://chat.example.test',
      client: MockClient(
        (_) async => http.Response('{"verificationRequired":true}', 201),
      ),
    );
    addTearDown(client.close);

    expect(
      await client.authenticate(
        'student@example.test',
        'password-test',
        name: 'Estudiante',
      ),
      isFalse,
    );
    expect(client.signedIn, isFalse);
  });
}
