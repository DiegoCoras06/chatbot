import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

class StudyCase {
  const StudyCase({
    required this.id,
    required this.title,
    required this.skill,
    required this.brief,
    required this.deliverable,
    required this.questions,
  });

  factory StudyCase.fromJson(Map<String, dynamic> json) => StudyCase(
    id: json['id'] as String,
    title: json['title'] as String,
    skill: json['skill'] as String,
    brief: json['brief'] as String,
    deliverable: json['deliverable'] as String,
    questions: List<String>.from(json['questions'] as List),
  );

  final String id;
  final String title;
  final String skill;
  final String brief;
  final String deliverable;
  final List<String> questions;
  bool get isFree => id == 'libre';
}

class Casebook {
  const Casebook(this.stages, this.free, this.cases);

  static Future<Casebook> load() async {
    final map =
        jsonDecode(await rootBundle.loadString('assets/cases.json'))
            as Map<String, dynamic>;
    return Casebook(
      List<String>.from(map['stages'] as List),
      StudyCase.fromJson(map['free'] as Map<String, dynamic>),
      (map['cases'] as List)
          .map((entry) => StudyCase.fromJson(entry as Map<String, dynamic>))
          .toList(growable: false),
    );
  }

  final List<String> stages;
  final StudyCase free;
  final List<StudyCase> cases;
}

enum TurnIntent {
  dialogue('dialogo'),
  hint('pista'),
  revise('revision');

  const TurnIntent(this.apiName);
  final String apiName;
}

class TutorReply {
  const TutorReply({
    required this.question,
    this.feedback = '',
    this.body = '',
    this.category = 'pregunta',
    this.origin = 'caso',
    this.savedVersion,
    this.savedStage,
    this.advance,
  });

  factory TutorReply.fromJson(Map<String, dynamic> json) {
    final question = json['question'];
    final feedback = json['feedback'];
    final body = json['body'] ?? '';
    final category = json['category'];
    final origin = json['origin'];
    if (question is! String ||
        feedback is! String ||
        body is! String ||
        (question.trim().isEmpty &&
            feedback.trim().isEmpty &&
            body.trim().isEmpty) ||
        category is! String ||
        !const ['ia', 'respaldo', 'demo', 'guia'].contains(origin)) {
      throw const FormatException('Turno incompleto');
    }
    return TutorReply(
      question: question,
      feedback: feedback,
      body: body,
      category: category,
      origin: origin as String,
      savedVersion: json['version'] as int?,
      savedStage: json['stage'] as int?,
      advance: json['advance'] as bool?,
    );
  }

  final String question;
  final String feedback;
  final String body;
  final String category;
  final String origin;
  final int? savedVersion, savedStage;
  final bool? advance;
  String get content =>
      [feedback, body, question].where((text) => text.isNotEmpty).join('\n\n');
  String get spoken => content
      .replaceAll(
        RegExp(r'```[^\n]*\n[\s\S]*?```'),
        'Consulta el código en el chat.',
      )
      .replaceAll(RegExp(r'[\x60*_#]'), '')
      .trim();

  String? get sourceLabel => switch (origin) {
    'ia' => 'OpenRouter',
    'respaldo' => 'Respaldo · IA no disponible',
    'demo' => 'Demostración',
    'guia' => 'Guía del caso',
    _ => null,
  };
}

class Exchange {
  const Exchange(this.message, this.reply);
  final String message;
  final TutorReply reply;
}

class TutorFailure implements Exception {
  const TutorFailure(this.message);
  final String message;
}

class SavedConversation {
  const SavedConversation({
    required this.id,
    required this.caseId,
    required this.title,
    required this.version,
    required this.stage,
    required this.hasProposal,
    required this.turns,
  });

  factory SavedConversation.fromJson(Map<String, dynamic> data) {
    final stage = data['stage'] as int;
    final version = data['version'] as int;
    if (stage < 0 || stage > 5 || version < 0 || version > 200) {
      throw const FormatException('Etapa o versión incorrecta');
    }
    return SavedConversation(
      id: data['id'] as String,
      caseId: data['caseId'] as String,
      title: data['title'] as String,
      version: version,
      stage: stage,
      hasProposal: data['hasProposal'] == true,
      turns: [
        for (final row in data['turns'] as List? ?? const [])
          Exchange(
            row['message'] as String,
            TutorReply.fromJson(row['reply'] as Map<String, dynamic>),
          ),
      ],
    );
  }

  final String id, caseId, title;
  final int version, stage;
  final bool hasProposal;
  final List<Exchange> turns;
}

String newConversationId() {
  final random = Random.secure();
  final bytes = List.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes
      .map((value) => value.toRadixString(16).padLeft(2, '0'))
      .join();
  return [
    hex.substring(0, 8),
    hex.substring(8, 12),
    hex.substring(12, 16),
    hex.substring(16, 20),
    hex.substring(20),
  ].join('-');
}

class TutorClient extends ChangeNotifier {
  TutorClient({String? baseUrl, http.Client? client})
    : baseUrl = baseUrl ?? const String.fromEnvironment('AGORA_API_URL'),
      _client = client ?? http.Client();

  final String baseUrl;
  final http.Client _client;
  String? _token;
  bool _requiresLogin = false;
  bool _closed = false;

  bool get isDemo => baseUrl.trim().isEmpty;
  bool get requiresLogin => _requiresLogin;
  bool get signedIn => _token != null;
  void close() {
    _closed = true;
    _token = null;
    _client.close();
    dispose();
  }

  void _setSession(String? token) {
    if (_closed || token == _token) return;
    _token = token;
    notifyListeners();
  }

  Future<void> initialize() async {
    if (!isDemo) {
      final status = await _request('GET', '/health');
      _requiresLogin = status['accounts'] == true;
    }
    if (const bool.fromEnvironment('AGORA_REQUIRE_AUTH') && !requiresLogin) {
      throw const TutorFailure(
        'Este servidor debe tener habilitado el acceso con cuenta.',
      );
    }
  }

  Future<bool> authenticate(
    String email,
    String password, {
    String? name,
  }) async {
    final value = await _request(
      'POST',
      name == null ? '/v1/session' : '/v1/signup',
      body: {'email': email, 'password': password, 'name': ?name},
    );
    final token = value['token'];
    if (token is String && token.isNotEmpty) {
      _setSession(token);
      return true;
    }
    if (name != null && value['verificationRequired'] == true) return false;
    throw const TutorFailure('No se pudo iniciar sesión. Reintenta.');
  }

  Future<void> signOut() async {
    try {
      await _request('DELETE', '/v1/session', protected: true);
    } finally {
      _setSession(null);
    }
  }

  Future<String> learningScope() async {
    if (!requiresLogin) return 'device';
    final payload = await _request('GET', '/v1/session', protected: true);
    if (payload['user'] case {'id': final String id} when id.isNotEmpty) {
      return 'account:$id';
    }
    throw const TutorFailure('No pudimos identificar tu cuenta.');
  }

  Future<List<SavedConversation>> history() async {
    final data = await _request('GET', '/v1/conversations', protected: true);
    return [
      for (final row in data['conversations'] as List)
        SavedConversation.fromJson(row as Map<String, dynamic>),
    ];
  }

  Future<SavedConversation> conversation(String id) async =>
      SavedConversation.fromJson(
        await _request(
          'GET',
          '/v1/conversations/${Uri.encodeComponent(id)}',
          protected: true,
        ),
      );

  Future<void> removeConversation(String id) async {
    await _request(
      'DELETE',
      '/v1/conversations/${Uri.encodeComponent(id)}',
      protected: true,
    );
  }

  Future<TutorReply> answer({
    required StudyCase studyCase,
    required int stage,
    required String message,
    required TurnIntent intent,
    required List<Exchange> previous,
    bool voiceMode = false,
    int? currentStage,
    String? conversationId,
    String? requestId,
    int? version,
  }) async {
    if (isDemo) {
      return TutorReply(
        question: intent == TurnIntent.hint
            ? '¿Qué dato podrías comprobar antes de decidir?'
            : studyCase.questions[stage],
        feedback: intent == TurnIntent.hint
            ? 'Separa primero los hechos de las suposiciones.'
            : '',
        category: intent == TurnIntent.hint ? 'pista' : 'repregunta',
        origin: 'demo',
      );
    }
    final data = await _request(
      'POST',
      '/v1/turn',
      protected: requiresLogin,
      body: {
        'caseId': studyCase.id,
        'message': message,
        'intent': intent.apiName,
        'channel': voiceMode ? 'voice' : 'text',
        if (requiresLogin) ...{
          'conversationId': conversationId,
          'requestId': requestId,
          'version': version,
        } else ...{
          'stage': stage,
          'currentStage': ?currentStage,
          'history': [
            for (final exchange in previous.skip(
              max(0, previous.length - 6),
            )) ...[
              {'role': 'user', 'content': exchange.message},
              {'role': 'assistant', 'content': exchange.reply.content},
            ],
          ],
        },
      },
    );
    try {
      final reply = TutorReply.fromJson(data);
      if (requiresLogin &&
          (reply.savedVersion == null ||
              reply.savedStage == null ||
              reply.savedStage! < 0 ||
              reply.savedStage! > 5)) {
        throw const FormatException('Turno no guardado');
      }
      return reply;
    } catch (_) {
      throw const TutorFailure(
        'Recibimos una respuesta incompleta. Puedes reintentar.',
      );
    }
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, Object?>? body,
    bool protected = false,
  }) async {
    final base = Uri.tryParse(baseUrl.trim());
    final local =
        base != null &&
        const ['localhost', '127.0.0.1', '10.0.2.2', '::1'].contains(base.host);
    if (base == null ||
        base.host.isEmpty ||
        base.userInfo.isNotEmpty ||
        base.hasQuery ||
        base.hasFragment ||
        !(base.scheme == 'https' || (base.scheme == 'http' && local))) {
      throw const TutorFailure(
        'Revisa la dirección HTTPS del servidor de Menthia.',
      );
    }
    final token = _token;
    if (protected && token == null) {
      throw const TutorFailure('Inicia sesión para continuar.');
    }
    final url = base.replace(
      path: base.path.replaceFirst(RegExp(r'/+$'), '') + path,
    );
    try {
      final request = http.Request(method, url);
      request.followRedirects = false;
      if (protected) request.headers['Authorization'] = 'Bearer ${token!}';
      if (body != null) {
        request.headers['Content-Type'] = 'application/json';
        request.body = jsonEncode(body);
      }
      final response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 35));
      if (protected && response.statusCode == 401 && token == _token) {
        _setSession(null);
      }
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (data is! Map<String, dynamic>) {
        throw const FormatException('Formato incorrecto');
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final detail = data['error'];
        throw TutorFailure(
          detail is String && detail.length <= 200
              ? detail
              : 'El servidor no pudo procesar la solicitud.',
        );
      }
      return data;
    } on TutorFailure {
      rethrow;
    } on TimeoutException {
      throw const TutorFailure(
        'El servidor tardó en responder. Puedes reintentar.',
      );
    } catch (_) {
      throw const TutorFailure(
        'No se pudo conectar con Menthia. Revisa tu conexión y reintenta.',
      );
    }
  }
}
