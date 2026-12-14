import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'design.dart';
import 'tutor.dart';

enum ArgumentKind {
  claim('Afirmación', Icons.chat_bubble_outline_rounded),
  evidence('Evidencia', Icons.fact_check_outlined),
  counter('Contraargumento', Icons.compare_arrows_rounded),
  question('Pregunta abierta', Icons.help_outline_rounded);

  const ArgumentKind(this.label, this.icon);
  final String label;
  final IconData icon;
}

typedef ArgumentPin = ({ArgumentKind kind, int source, String quote});
typedef ArgumentLink = ({int source, int target, ArgumentKind kind});
typedef LearningNote = ({
  String id,
  String title,
  String caseId,
  String? conversationId,
  String conclusion,
  String change,
  String question,
});

class LearningStore {
  LearningStore(this._client);
  final TutorClient _client;
  String? _scope;
  final _storage = SharedPreferencesAsync();

  Future<String> _prefix(String collection) async {
    final scope = _scope ??= await _client.learningScope();
    return 'menthia.$collection.${base64Url.encode(utf8.encode(scope))}.';
  }

  Future<List<Map<String, dynamic>>> _items(String prefix) async {
    final keys =
        (await _storage.getKeys())
            .where((key) => key.startsWith(prefix))
            .toList()
          ..sort();
    return [
      for (final key in keys)
        if (await _storage.getString(key) case final raw?)
          jsonDecode(raw) as Map<String, dynamic>,
    ];
  }

  Future<List<LearningNote>> notes() async {
    final items = await _items(await _prefix('notes'));
    return [
      for (final r in items.reversed)
        (
          id: r['id'] as String,
          title: r['title'] as String,
          caseId: r['caseId'] as String,
          conversationId: r['conversationId'] as String?,
          conclusion: r['conclusion'] as String,
          change: r['change'] as String,
          question: r['question'] as String,
        ),
    ];
  }

  Future<void> saveNote(LearningNote entry) async => _storage.setString(
    '${await _prefix('notes')}${entry.id}',
    jsonEncode({
      'id': entry.id,
      'title': entry.title,
      'caseId': entry.caseId,
      'conversationId': entry.conversationId,
      'conclusion': entry.conclusion,
      'change': entry.change,
      'question': entry.question,
    }),
  );

  Future<void> deleteNote(String id) async =>
      _storage.remove('${await _prefix('notes')}$id');

  Future<String> _mapPrefix(String session) async =>
      '${await _prefix('arguments')}${Uri.encodeComponent(session)}.';

  Future<List<ArgumentPin>> pins(String session) async {
    final items = await _items(await _mapPrefix(session));
    return [
      for (final r in items)
        (
          kind: ArgumentKind.values.byName(r['kind'] as String),
          source: r['source'] as int,
          quote: r['quote'] as String,
        ),
    ]..sort((a, b) => a.source.compareTo(b.source));
  }

  Future<void> savePin(String session, ArgumentPin pin) async =>
      _storage.setString(
        '${await _mapPrefix(session)}${pin.source}',
        jsonEncode({
          'kind': pin.kind.name,
          'source': pin.source,
          'quote': pin.quote,
        }),
      );

  Future<void> deletePin(String session, int source) async {
    for (final link in await links(session)) {
      if (link.source == source || link.target == source) {
        await _storage.remove('${await _linkPrefix(session)}${link.source}');
      }
    }
    await _storage.remove('${await _mapPrefix(session)}$source');
  }

  Future<String> _linkPrefix(String session) async =>
      '${await _prefix('connections')}${Uri.encodeComponent(session)}.';

  Future<List<ArgumentLink>> links(String session) async => [
    for (final link in await _items(await _linkPrefix(session)))
      (
        source: link['source'] as int,
        target: link['target'] as int,
        kind: ArgumentKind.values.byName(link['kind'] as String),
      ),
  ];

  Future<void> saveLink(String session, ArgumentLink link) async {
    final entries = await pins(session);
    if (!entries.any(
          (pin) => pin.source == link.source && pin.kind == link.kind,
        ) ||
        !entries.any(
          (pin) => pin.source == link.target && pin.kind == ArgumentKind.claim,
        ) ||
        link.kind == ArgumentKind.claim ||
        link.source == link.target) {
      throw StateError('La conexión necesita una afirmación y otro mensaje.');
    }
    await _storage.setString(
      '${await _linkPrefix(session)}${link.source}',
      jsonEncode({
        'source': link.source,
        'target': link.target,
        'kind': link.kind.name,
      }),
    );
  }
}

class LearningBookPage extends StatefulWidget {
  const LearningBookPage({
    super.key,
    required this.store,
    required this.onResume,
    this.onPractice,
  });
  final LearningStore store;
  final Future<void> Function(LearningNote) onResume;
  final Future<void> Function(LearningNote)? onPractice;

  @override
  State<LearningBookPage> createState() => _LearningBookPageState();
}

class _LearningBookPageState extends State<LearningBookPage> {
  late Future<List<LearningNote>> _notes = widget.store.notes();
  bool _busy = false;
  void _reload() {
    final next = widget.store.notes();
    setState(() {
      _notes = next;
    });
  }

  Future<void> _remove(LearningNote note) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar esta nota'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.store.deleteNote(note.id);
      if (mounted) _reload();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo eliminar la nota.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resume(
    LearningNote note,
    Future<void> Function(LearningNote) open,
  ) async {
    setState(() => _busy = true);
    try {
      await open(note);
      if (mounted) _reload();
    } on TutorFailure catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Cuaderno de aprendizaje')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: FutureBuilder<List<LearningNote>>(
          future: _notes,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(
                child: FilledButton(
                  onPressed: _reload,
                  child: const Text('Reintentar cuaderno'),
                ),
              );
            }
            final notes = snapshot.data!;
            if (notes.isEmpty) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Abre el resumen de una conversación y guarda tu primera conclusión.',
                  ),
                ),
              );
            }
            return ListView(
              padding: const EdgeInsets.all(18),
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Text(
                    'Tus notas se guardan en este dispositivo.',
                    style: TextStyle(color: context.colors.onSurfaceVariant),
                  ),
                ),
                for (final note in notes)
                  Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    color: context.colors.surfaceContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  note.title,
                                  style: context.typography.titleMedium,
                                ),
                              ),
                              IconButton(
                                tooltip: 'Eliminar nota',
                                onPressed: _busy ? null : () => _remove(note),
                                icon: const Icon(Icons.delete_outline_rounded),
                              ),
                            ],
                          ),
                          SelectableText(note.conclusion),
                          if (note.change.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text(
                              'Qué cambió',
                              style: context.typography.titleMedium,
                            ),
                            SelectableText(note.change),
                          ],
                          if (note.question.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text(
                              'Pregunta pendiente',
                              style: context.typography.titleMedium,
                            ),
                            SelectableText(note.question),
                          ],
                          const SizedBox(height: 9),
                          Wrap(
                            spacing: 8,
                            children: [
                              if (widget.onPractice case final practice?
                                  when note.question.isNotEmpty)
                                FilledButton.tonalIcon(
                                  onPressed: _busy
                                      ? null
                                      : () => _resume(note, practice),
                                  icon: const Icon(Icons.play_arrow_rounded),
                                  label: const Text('Practicar esta pregunta'),
                                ),
                              OutlinedButton(
                                onPressed: _busy
                                    ? null
                                    : () => _resume(note, widget.onResume),
                                child: const Text('Retomar práctica'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

class NoteEditor extends StatefulWidget {
  const NoteEditor({
    super.key,
    required this.question,
    required this.onSave,
    this.initialConclusion = '',
    this.initialChange = '',
  });
  final String question;
  final String initialConclusion;
  final String initialChange;
  final Future<void> Function(String conclusion, String change, String question)
  onSave;

  @override
  State<NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends State<NoteEditor> {
  late final _conclusion = TextEditingController(
    text: widget.initialConclusion,
  );
  late final _change = TextEditingController(text: widget.initialChange);
  late final _question = TextEditingController(text: widget.question);
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _conclusion.dispose();
    _change.dispose();
    _question.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final text = _conclusion.text.trim();
    if (text.isEmpty) {
      setState(() => _error = 'Escribe una conclusión.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave(text, _change.text.trim(), _question.text.trim());
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'No pudimos guardar tu nota. Reintenta.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Guardar conclusión'),
    content: SizedBox(
      width: 470,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _conclusion,
              maxLines: 3,
              maxLength: 1800,
              enabled: !_saving,
              decoration: const InputDecoration(labelText: 'Mi conclusión'),
            ),
            TextField(
              controller: _change,
              maxLines: 2,
              maxLength: 1100,
              enabled: !_saving,
              decoration: const InputDecoration(
                labelText: 'Qué cambió en mi forma de pensar',
              ),
            ),
            TextField(
              controller: _question,
              maxLines: 2,
              maxLength: 500,
              enabled: !_saving,
              decoration: const InputDecoration(
                labelText: 'Pregunta pendiente',
              ),
            ),
            if (_error case final error?)
              Text(error, style: TextStyle(color: context.colors.error)),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.of(context).pop(),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: _saving ? null : _save,
        child: Text(_saving ? 'Guardando…' : 'Guardar'),
      ),
    ],
  );
}

class ArgumentMapSheet extends StatefulWidget {
  const ArgumentMapSheet({
    super.key,
    required this.store,
    required this.session,
    this.onSource,
    this.onClose,
  });
  final LearningStore store;
  final String session;
  final ValueChanged<int>? onSource;
  final VoidCallback? onClose;

  @override
  State<ArgumentMapSheet> createState() => _ArgumentMapSheetState();
}

typedef _MapEntries = ({List<ArgumentPin> pins, List<ArgumentLink> links});

class _ArgumentMapSheetState extends State<ArgumentMapSheet> {
  late Future<_MapEntries> _entries = _load();

  Future<_MapEntries> _load() async => (
    pins: await widget.store.pins(widget.session),
    links: await widget.store.links(widget.session),
  );

  void _reload() {
    final next = _load();
    setState(() {
      _entries = next;
    });
  }

  void _open(int source) {
    if (widget.onSource case final onSource?) {
      onSource(source);
    } else {
      Navigator.pop(context, source);
    }
  }

  Future<void> _connect(ArgumentPin pin, Iterable<ArgumentPin> claims) async {
    final linked = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Vincular con una afirmación'),
        children: [
          for (final claim in claims)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, claim.source),
              child: Text(
                claim.quote,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
      ),
    );
    if (!mounted || linked == null) return;
    try {
      await widget.store.saveLink(widget.session, (
        source: pin.source,
        target: linked,
        kind: pin.kind,
      ));
      if (mounted) _reload();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo guardar la conexión.')),
        );
      }
    }
  }

  Widget _entry(
    ArgumentPin pin,
    Iterable<ArgumentPin> claims,
    List<ArgumentLink> links,
  ) {
    final link = links
        .where((item) => item.source == pin.source && item.kind == pin.kind)
        .firstOrNull;
    final target = claims
        .where((claim) => claim.source == link?.target)
        .firstOrNull;
    return Card(
      color: context.colors.surfaceContainer,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            title: Text(
              pin.quote,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            onTap: () => _open(pin.source),
            trailing: IconButton(
              tooltip: 'Quitar del mapa',
              onPressed: () => _remove(pin.source),
              icon: const Icon(Icons.close_rounded, size: 20),
            ),
          ),
          if (pin.kind != ArgumentKind.claim && claims.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
              child: Wrap(
                children: [
                  if (target != null)
                    TextButton(
                      onPressed: () => _open(target.source),
                      child: Text(
                        '${switch (pin.kind) {
                          ArgumentKind.evidence => 'Respalda',
                          ArgumentKind.counter => 'Cuestiona',
                          _ => 'Pregunta sobre',
                        }} · ${target.quote}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  IconButton(
                    tooltip: target == null
                        ? 'Vincular con una afirmación'
                        : 'Cambiar conexión',
                    onPressed: () => _connect(pin, claims),
                    icon: const Icon(Icons.link_rounded),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _remove(int source) async {
    try {
      await widget.store.deletePin(widget.session, source);
      if (mounted) _reload();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No se pudo quitar el mensaje del mapa.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: widget.onClose == null
            ? MediaQuery.sizeOf(context).height * .83
            : double.infinity,
      ),
      child: FutureBuilder<_MapEntries>(
        future: _entries,
        builder: (context, snapshot) {
          final pins = snapshot.data?.pins ?? const <ArgumentPin>[];
          final links = snapshot.data?.links ?? const <ArgumentLink>[];
          final claims = pins.where((pin) => pin.kind == ArgumentKind.claim);
          return ListView(
            shrinkWrap: true,
            padding: EdgeInsets.fromLTRB(
              16,
              widget.onClose == null ? 0 : 12,
              16,
              16,
            ),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Mapa de argumentos',
                      style: widget.onClose == null
                          ? context.typography.headlineSmall
                          : context.typography.titleLarge,
                    ),
                  ),
                  if (widget.onClose != null)
                    IconButton(
                      tooltip: 'Cerrar mapa',
                      onPressed: widget.onClose,
                      icon: const Icon(Icons.close_rounded),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              if (snapshot.connectionState != ConnectionState.done)
                const Center(child: CircularProgressIndicator())
              else if (snapshot.hasError)
                OutlinedButton(
                  onPressed: _reload,
                  child: const Text('Reintentar mapa'),
                )
              else if (pins.isEmpty)
                const Text(
                  'Usa «Añadir al mapa» en un mensaje. Luego conecta evidencias, contraargumentos o preguntas con una afirmación.',
                )
              else
                LayoutBuilder(
                  builder: (context, size) {
                    final columns =
                        size.maxWidth >= 760 &&
                        MediaQuery.textScalerOf(context).scale(16) <= 20;
                    return Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final kind in ArgumentKind.values)
                          SizedBox(
                            width: columns
                                ? (size.maxWidth - 30) / 4 - .1
                                : size.maxWidth,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: context.colors.surfaceContainerHigh,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: context.colors.outlineVariant,
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(
                                          kind.icon,
                                          size: 19,
                                          color: context.colors.secondary,
                                        ),
                                        const SizedBox(width: 7),
                                        Flexible(
                                          child: Text(
                                            kind.label,
                                            style:
                                                context.typography.titleMedium,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    if (!pins.any((pin) => pin.kind == kind))
                                      Text(
                                        'Sin mensajes marcados',
                                        style: TextStyle(
                                          color:
                                              context.colors.onSurfaceVariant,
                                        ),
                                      ),
                                    for (final pin in pins.where(
                                      (pin) => pin.kind == kind,
                                    ))
                                      _entry(pin, claims, links),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
            ],
          );
        },
      ),
    ),
  );
}
