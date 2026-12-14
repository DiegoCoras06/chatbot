import 'dart:async';

import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import 'avatar.dart';
import 'circuit_lines.dart';
import 'design.dart';
import 'learning.dart';
import 'tutor.dart';
import 'voice.dart';

class Conversation extends StatefulWidget {
  const Conversation({
    super.key,
    required this.studyCase,
    required this.stages,
    required this.client,
    this.startInVoiceMode = false,
    this.saved,
    this.initialDraft,
    this.practiceNote,
  });
  final StudyCase studyCase;
  final List<String> stages;
  final TutorClient client;
  final bool startInVoiceMode;
  final SavedConversation? saved;
  final String? initialDraft;
  final LearningNote? practiceNote;

  @override
  State<Conversation> createState() => _ConversationState();
}

class _ConversationState extends State<Conversation>
    with WidgetsBindingObserver {
  final _draft = TextEditingController();
  final _draftFocus = FocusNode();
  final _scroll = ItemScrollController();
  final _voice = VoiceTools.shared;
  final _exchanges = <Exchange>[];
  String? _pending;
  String? _failure;
  String? _voiceNotice;
  bool _canRetryMic = false;
  bool _dictatedDraft = false;
  int _stage = 0;
  int _version = 0;
  String? _conversationId;
  ({String message, TurnIntent intent, String id})? _retry;
  int? _speaking;
  int _speechGeneration = 0;
  int _dictationGeneration = 0;
  bool _listening = false;
  bool _voiceBusy = false;
  bool _hasProposal = false;
  bool _interrupted = false;
  bool _lightweight = false;
  bool _mapOpen = false;
  int _mapRevision = 0;
  late bool _autoRead = widget.startInVoiceMode;
  late bool _immersive = widget.startInVoiceMode;
  late final _learning = LearningStore(widget.client);
  late final _learningSession = _conversationId ?? newConversationId();

  bool get _sending => _pending != null;
  StudyCase get _studyCase => widget.studyCase;

  List<String> get _starterPrompts => _studyCase.isFree
      ? const [
          '¿Cómo distingo un hecho de una opinión?',
          'Ayúdame a examinar los supuestos de una idea.',
          '¿Puedes darme un ejemplo de un argumento bien fundamentado?',
        ]
      : const [
          '¿Qué hechos del caso conviene identificar primero?',
          'Ayúdame a detectar los supuestos del reporte.',
          '¿Qué evidencia necesitaría para comparar dos explicaciones?',
        ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.initialDraft case final draft?) _draft.text = draft;
    final saved = widget.saved;
    if (widget.client.requiresLogin) {
      _conversationId = saved?.id ?? newConversationId();
    }
    if (saved != null) {
      _stage = saved.stage;
      _version = saved.version;
      _hasProposal = saved.hasProposal;
      _exchanges.addAll(saved.turns);
      _toBottom();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _dictationGeneration++;
      _speechGeneration++;
      if (mounted) {
        setState(() {
          _listening = false;
          _voiceBusy = false;
          _speaking = null;
        });
      }
      unawaited(_releaseVoice());
    }
  }

  Future<void> _releaseVoice() async {
    try {
      await _voice.cancelListening();
    } catch (_) {}
    try {
      await _voice.stopSpeaking();
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _dictationGeneration++;
    _speechGeneration++;
    unawaited(_releaseVoice());
    _draft.dispose();
    _draftFocus.dispose();
    super.dispose();
  }

  void _toBottom() {
    final index = _sending
        ? 2 + _exchanges.length * 2
        : 1 + _exchanges.length * 2;
    _goTo(index);
  }

  void _goTo(int index) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.isAttached) return;
      if (MediaQuery.disableAnimationsOf(context)) {
        _scroll.jumpTo(index: index);
      } else {
        unawaited(
          _scroll.scrollTo(
            index: index,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
          ),
        );
      }
    });
  }

  Future<void> _send([TurnIntent intent = TurnIntent.dialogue]) async {
    return _sendMessage(intent);
  }

  Future<void> _sendMessage(TurnIntent intent, {String? quickAction}) async {
    if (_sending || _listening || _voiceBusy) return;
    final draft = _draft.text.trim();
    final message = switch (intent) {
      TurnIntent.dialogue => quickAction ?? draft,
      TurnIntent.hint => _hintRequest,
      TurnIntent.revise => _revisionRequest,
    };
    if (message.isEmpty) return;
    if (message.length > 1800) {
      setState(() => _failure = 'Acorta tu mensaje a 1800 caracteres.');
      return;
    }
    final last = widget.stages.length - 1;
    final target = switch (intent) {
      TurnIntent.hint => _stage,
      TurnIntent.revise => last,
      TurnIntent.dialogue => (_stage + 1).clamp(0, last),
    };
    final past = List<Exchange>.of(_exchanges);
    if (widget.client.requiresLogin &&
        (_retry?.message != message || _retry?.intent != intent)) {
      _retry = (message: message, intent: intent, id: newConversationId());
    }
    _dictationGeneration++;
    setState(() {
      _pending = message;
      _failure = null;
      _voiceNotice = null;
      _canRetryMic = false;
      _interrupted = false;
      if (intent == TurnIntent.dialogue && quickAction == null) {
        _draft.clear();
        _dictatedDraft = false;
      }
    });
    _toBottom();
    try {
      final reply = await widget.client.answer(
        studyCase: _studyCase,
        stage: target,
        message: message,
        intent: intent,
        previous: past,
        voiceMode: _autoRead,
        currentStage: _stage,
        conversationId: _conversationId,
        requestId: _retry?.id,
        version: _version,
      );
      if (!mounted) return;
      setState(() {
        _pending = null;
        _exchanges.add(Exchange(message, reply));
        _retry = null;
        _version = reply.savedVersion ?? _version;
        if (reply.origin != 'guia') {
          _stage =
              reply.savedStage ??
              (reply.origin != 'ia' ||
                      intent == TurnIntent.revise ||
                      reply.advance == true
                  ? target
                  : _stage);
          if (intent == TurnIntent.dialogue) _hasProposal = true;
        }
      });
      _toBottom();
      if (_autoRead && !_listening && !_voiceBusy) {
        unawaited(_read(_exchanges.length, reply.spoken, toggle: false));
      }
    } on TutorFailure catch (error) {
      if (!mounted) return;
      setState(() {
        _pending = null;
        _failure = error.message;
        if (intent == TurnIntent.dialogue && quickAction == null) {
          _draft.value = TextEditingValue(
            text: draft,
            selection: TextSelection.collapsed(offset: draft.length),
          );
        }
      });
    }
  }

  Future<void> _toggleMic() async {
    if (_sending || _voiceBusy) return;
    if (_listening) {
      setState(() => _voiceBusy = true);
      try {
        await _voice.stopListening();
      } catch (_) {
        if (mounted) {
          setState(() {
            _voiceNotice = 'El micrófono se interrumpió.';
            _canRetryMic = true;
          });
        }
      } finally {
        if (mounted) {
          setState(() {
            _voiceBusy = false;
            _listening = false;
          });
        }
      }
      return;
    }
    final prefix = _draft.text.trimRight();
    final generation = ++_dictationGeneration;
    setState(() {
      _voiceBusy = true;
      _voiceNotice = null;
      _canRetryMic = false;
      _interrupted = false;
    });
    try {
      _speechGeneration++;
      if (_speaking != null) {
        setState(() => _speaking = null);
        await _voice.stopSpeaking();
      }
      if (!mounted || generation != _dictationGeneration) return;
      final available = await _voice.prepare(
        onStatus: (status) {
          if (mounted &&
              generation == _dictationGeneration &&
              (status == 'notListening' || status == 'done')) {
            setState(() => _listening = false);
          }
        },
        onError: () {
          if (mounted && generation == _dictationGeneration) {
            setState(() {
              _listening = false;
              _canRetryMic = true;
              _voiceNotice =
                  'No se pudo reconocer la voz. Revisa el micrófono o escribe tu respuesta.';
            });
          }
        },
      );
      if (!mounted || generation != _dictationGeneration) return;
      if (!available) {
        setState(() {
          _voiceNotice =
              'Revisa el permiso de micrófono y vuelve a intentarlo. También puedes escribir.';
          _canRetryMic = true;
        });
        return;
      }
      setState(() => _listening = true);
      await _voice.listen((words) {
        if (!mounted ||
            generation != _dictationGeneration ||
            words.trim().isEmpty) {
          return;
        }
        final combined = prefix.isEmpty ? words : '$prefix $words';
        final text = combined.length > 1800
            ? combined.substring(0, 1800)
            : combined;
        _draft.value = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        );
        if (!_dictatedDraft) setState(() => _dictatedDraft = true);
      });
    } catch (_) {
      if (mounted && generation == _dictationGeneration) {
        setState(() {
          _listening = false;
          _voiceNotice = 'El dictado no está disponible en este dispositivo.';
          _canRetryMic = true;
        });
      }
    } finally {
      if (mounted && generation == _dictationGeneration) {
        setState(() => _voiceBusy = false);
      }
    }
  }

  Future<void> _read(int index, String text, {bool toggle = true}) async {
    if (_listening || _voiceBusy) return;
    final stop = toggle && _speaking == index;
    final generation = ++_speechGeneration;
    setState(() {
      _speaking = stop ? null : index;
      _voiceNotice = null;
      _canRetryMic = false;
      _interrupted = stop;
    });
    try {
      await _voice.stopSpeaking();
      if (!mounted || generation != _speechGeneration || stop) return;
      await _voice.speak(text);
    } catch (_) {
      if (mounted && generation == _speechGeneration) {
        setState(
          () => _voiceNotice =
              'La lectura no está disponible en este dispositivo.',
        );
      }
    } finally {
      if (mounted && generation == _speechGeneration) {
        setState(() => _speaking = null);
      }
    }
  }

  void _showCase() => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 22),
        child: _CasePanel(
          studyCase: _studyCase,
          stages: widget.stages,
          stage: _stage,
        ),
      ),
    ),
  );

  void _fillDraft(String text) {
    if (_dictatedDraft) setState(() => _dictatedDraft = false);
    _draft.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _draftFocus.requestFocus();
  }

  Future<void> _pin(int source, String quote) async {
    final kind = await showModalBottomSheet<ArgumentKind>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 6),
              child: Text(
                'Añadir al mapa de argumentos',
                style: context.typography.titleMedium,
              ),
            ),
            for (final kind in ArgumentKind.values)
              ListTile(
                leading: Icon(kind.icon),
                title: Text(kind.label),
                onTap: () => Navigator.of(context).pop(kind),
              ),
          ],
        ),
      ),
    );
    if (!mounted || kind == null) return;
    try {
      await _learning.savePin(_learningSession, (
        kind: kind,
        source: source,
        quote: quote,
      ));
      if (mounted) {
        setState(() => _mapRevision++);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${kind.label} guardada en el mapa.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No pudimos guardar este mensaje en el mapa.'),
          ),
        );
      }
    }
  }

  Future<void> _showMap() async {
    if (!_immersive && MediaQuery.sizeOf(context).width >= 1100) {
      setState(() => _mapOpen = !_mapOpen);
      return;
    }
    final source = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 930),
      builder: (context) =>
          ArgumentMapSheet(store: _learning, session: _learningSession),
    );
    if (!mounted || source == null) return;
    if (_immersive) setState(() => _immersive = false);
    _goTo(source);
  }

  Future<void> _saveConclusion(String suggestion) async {
    final practice = widget.practiceNote;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => NoteEditor(
        question: practice?.question ?? suggestion,
        initialChange: practice?.change ?? '',
        initialConclusion: practice?.conclusion ?? '',
        onSave: (conclusion, change, question) => _learning.saveNote((
          id:
              practice?.id ??
              '${DateTime.now().microsecondsSinceEpoch}-${newConversationId()}',
          title: _studyCase.title,
          caseId: _studyCase.id,
          conversationId: _conversationId,
          conclusion: conclusion,
          change: change,
          question: question,
        )),
      ),
    );
    if (mounted && saved == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Conclusión guardada en tu cuaderno.')),
      );
    }
  }

  Future<void> _showSummary() async {
    final latest = _exchanges.lastOrNull;
    if (latest == null) return;
    _draftFocus.unfocus();
    final next = latest.reply.category == 'solución'
        ? '¿En qué otra situación podría aplicar esta explicación?'
        : '¿Qué evidencia me ayudaría a revisar mi conclusión?';
    final ideas = _exchanges.asMap().entries.where((entry) {
      final message = entry.value.message;
      return message != _hintRequest &&
          message != _revisionRequest &&
          message != widget.practiceNote?.question &&
          !message.startsWith('Quiero practicar un reto de transferencia.') &&
          !_TutorCard._actions.any(
            (action) => message.startsWith('${action.$2} Sobre este pasaje: «'),
          );
    });
    final firstIdea = ideas.firstOrNull;
    final lastIdea = ideas.lastOrNull;
    final changed =
        firstIdea?.value.message.trim() != lastIdea?.value.message.trim();
    final useNext = await showModalBottomSheet<_SummaryAction>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Resumen de la sesión',
                style: context.typography.headlineSmall,
              ),
              const SizedBox(height: 7),
              Text(
                '${_studyCase.title} · ${widget.stages[_stage]}',
                style: TextStyle(color: context.colors.onSurfaceVariant),
              ),
              const SizedBox(height: 22),
              Text(
                'Evolución de mi idea',
                style: context.typography.titleLarge,
              ),
              const SizedBox(height: 10),
              LayoutBuilder(
                builder: (context, size) {
                  final sideBySide = changed && size.maxWidth >= 440;
                  final entries = [
                    if (firstIdea != null)
                      _ideaExcerpt(
                        'Punto de partida',
                        firstIdea.value.message,
                        2 + firstIdea.key * 2,
                      ),
                    if (changed && lastIdea != null)
                      _ideaExcerpt(
                        'Última aportación',
                        lastIdea.value.message,
                        2 + lastIdea.key * 2,
                      ),
                  ];
                  if (entries.isEmpty) {
                    return const Text(
                      'Escribe tu propia idea en el chat para poder compararla después.',
                    );
                  }
                  return Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final item in entries)
                        SizedBox(
                          width: sideBySide
                              ? (size.maxWidth - 10) / 2 - .1
                              : size.maxWidth,
                          child: item,
                        ),
                    ],
                  );
                },
              ),
              if (changed) ...[
                const SizedBox(height: 8),
                const Text('¿Qué evidencia o pregunta influyó en tu idea?'),
              ],
              const SizedBox(height: 18),
              Text(
                'Última intervención de Menthia',
                style: context.typography.titleMedium,
              ),
              const SizedBox(height: 6),
              MarkdownBody(
                data: latest.reply.content,
                selectable: true,
                imageBuilder: (_, title, alt) => Text(alt ?? title ?? ''),
              ),
              const SizedBox(height: 18),
              Text(
                'Para seguir practicando',
                style: context.typography.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(next),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).pop(_SummaryAction.save),
                icon: const Icon(Icons.bookmark_add_outlined),
                label: Text(
                  widget.practiceNote == null
                      ? 'Guardar en el cuaderno'
                      : 'Actualizar nota',
                ),
              ),
              if (_draft.text.isEmpty) ...[
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: () =>
                      Navigator.of(context).pop(_SummaryAction.question),
                  child: const Text('Usar esta pregunta'),
                ),
                TextButton.icon(
                  onPressed: () =>
                      Navigator.of(context).pop(_SummaryAction.transfer),
                  icon: const Icon(Icons.swap_horiz_rounded),
                  label: const Text('Iniciar reto de transferencia'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    if (!mounted) return;
    switch (useNext) {
      case _SummaryAction.question:
        if (_draft.text.isEmpty) _fillDraft(next);
      case _SummaryAction.save:
        await _saveConclusion(next);
      case _SummaryAction.transfer:
        if (_draft.text.isEmpty) {
          final example = _studyCase.title.toLowerCase().contains('agua')
              ? 'un centro educativo estudia cambiar su forma de evaluar'
              : 'un barrio debe decidir cómo distribuir el agua durante una sequía';
          final context = String.fromCharCodes(
            (lastIdea?.value.message ?? latest.message).runes.take(260),
          );
          _fillDraft(
            'Quiero practicar un reto de transferencia. En un caso distinto, '
            '$example. Ayúdame a aplicar la forma de razonar de mi última '
            'intervención («$context»). Plantea una pregunta a la vez.',
          );
        }
      case null:
        break;
    }
  }

  Widget _ideaExcerpt(String heading, String message, int source) => Card(
    child: Padding(
      padding: const EdgeInsets.all(13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(heading, style: context.typography.titleSmall),
          const SizedBox(height: 6),
          SelectableText(message),
          TextButton.icon(
            onPressed: () {
              Navigator.of(context).pop();
              if (_immersive) setState(() => _immersive = false);
              _goTo(source);
            },
            icon: const Icon(Icons.north_east_rounded, size: 15),
            label: const Text('Ver mensaje'),
          ),
        ],
      ),
    ),
  );

  AvatarMode get _avatarMode => AvatarMode.resolve(
    listening: _listening,
    thinking: _sending,
    error: _failure != null || _voiceNotice != null,
    interrupted: _interrupted,
    feedback: _exchanges.lastOrNull?.reply.feedback.isNotEmpty == true,
    hasTurn: _exchanges.isNotEmpty,
  );

  void _toggleAutoRead() => setState(() => _autoRead = !_autoRead);

  Future<void> _voiceSettings() => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (context) => StatefulBuilder(
      builder: (context, updateSheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.volume_up_outlined),
                title: const Text('Volumen de la mentora'),
                subtitle: Slider(
                  value: _voice.volume,
                  divisions: 20,
                  label: '${(_voice.volume * 100).round()} %',
                  onChanged: (value) {
                    updateSheet(
                      () => unawaited(
                        _voice.setVolume(value).catchError((Object _) {}),
                      ),
                    );
                  },
                ),
              ),
              SwitchListTile(
                secondary: const Icon(Icons.battery_saver_outlined),
                title: const Text('Movimiento reducido'),
                subtitle: const Text(
                  'Pausa los pulsos del circuito y el movimiento en reposo',
                ),
                value: _lightweight,
                onChanged: (value) {
                  setState(() => _lightweight = value);
                  updateSheet(() {});
                },
              ),
            ],
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final initial = TutorReply(question: _studyCase.questions.first);
    final blocked = _sending || _listening || _voiceBusy;
    final wide = MediaQuery.sizeOf(context).width >= 860;
    return Scaffold(
      appBar: AppBar(
        leading: _immersive
            ? IconButton(
                tooltip: 'Volver al chat',
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: () {
                  setState(() => _immersive = false);
                  if (_exchanges.isNotEmpty || _sending) _toBottom();
                },
              )
            : null,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _studyCase.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            Text(
              '${widget.stages[_stage]} · ${_stage + 1} de ${widget.stages.length}',
              style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          if (!wide && !_immersive)
            IconButton(
              tooltip: 'Leer el caso y sus etapas',
              icon: const Icon(Icons.description_outlined),
              onPressed: _showCase,
            ),
          IconButton(
            tooltip: 'Mapa de argumentos',
            icon: const Icon(Icons.account_tree_outlined),
            isSelected:
                _mapOpen &&
                !_immersive &&
                MediaQuery.sizeOf(context).width >= 1100,
            selectedIcon: Icon(
              Icons.account_tree_rounded,
              color: colors.primary,
            ),
            onPressed: _showMap,
          ),
          if (!_immersive)
            IconButton(
              tooltip: 'Abrir escenario de voz',
              icon: const Icon(Icons.headset_mic_outlined),
              onPressed: () {
                _draftFocus.unfocus();
                setState(() {
                  _immersive = true;
                  _autoRead = true;
                });
              },
            ),
          IconButton(
            tooltip: _autoRead
                ? 'Desactivar lectura automática'
                : 'Activar lectura automática',
            isSelected: _autoRead,
            icon: const Icon(Icons.volume_off_outlined),
            selectedIcon: Icon(Icons.volume_up_rounded, color: colors.primary),
            onPressed: _toggleAutoRead,
          ),
          const SizedBox(width: 7),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(2),
          child: LinearProgressIndicator(
            value: (_stage + 1) / widget.stages.length,
            minHeight: 2,
            backgroundColor: colors.outlineVariant,
            color: colors.primary,
            semanticsLabel: 'Etapa de la sesión',
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1310),
            child: LayoutBuilder(
              builder: (context, viewport) {
                final showCompactStage =
                    !wide &&
                    viewport.maxHeight >= 610 &&
                    MediaQuery.viewInsetsOf(context).bottom == 0;
                final studio = _VoiceStudio(
                  mode: _avatarMode,
                  voice: _voice,
                  lightweight: _lightweight,
                  voiceMode: _autoRead,
                  immersive: _immersive,
                  onSettings: _voiceSettings,
                  onChangeMode: _toggleAutoRead,
                  isReading: _speaking != null,
                  isListening: _listening,
                  onRead: _listening || _voiceBusy
                      ? null
                      : () {
                          if (_speaking != null) {
                            unawaited(_read(_speaking!, ''));
                          } else {
                            final last = _exchanges.isEmpty
                                ? initial
                                : _exchanges.last.reply;
                            unawaited(_read(_exchanges.length, last.spoken));
                          }
                        },
                  onMic: _sending || _voiceBusy ? null : _toggleMic,
                );
                if (_immersive) {
                  return _immersiveVoice(context, studio, blocked);
                }
                return Row(
                  children: [
                    if (wide)
                      SizedBox(
                        width: viewport.maxWidth >= 1100 ? 290 : 270,
                        child: ListView(
                          padding: const EdgeInsets.all(16),
                          children: [
                            SizedBox(
                              height: viewport.maxHeight < 610 ? 288 : 386,
                              child: studio,
                            ),
                            const SizedBox(height: 16),
                            _CasePanel(
                              studyCase: _studyCase,
                              stages: widget.stages,
                              stage: _stage,
                            ),
                          ],
                        ),
                      ),
                    if (wide)
                      VerticalDivider(width: 1, color: colors.outlineVariant),
                    Expanded(
                      child: Column(
                        children: [
                          if (showCompactStage)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(12, 9, 12, 1),
                              child: SizedBox(height: 138, child: studio),
                            ),
                          Expanded(
                            child: _transcript(context, initial, blocked, wide),
                          ),
                          _composer(context, blocked),
                        ],
                      ),
                    ),
                    if (_mapOpen && viewport.maxWidth >= 1100) ...[
                      VerticalDivider(width: 1, color: colors.outlineVariant),
                      SizedBox(
                        width: 302,
                        child: ColoredBox(
                          color: colors.surfaceContainer,
                          child: ArgumentMapSheet(
                            key: ValueKey(_mapRevision),
                            store: _learning,
                            session: _learningSession,
                            onSource: _goTo,
                            onClose: () => setState(() => _mapOpen = false),
                          ),
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _transcript(
    BuildContext context,
    TutorReply initial,
    bool blocked,
    bool wide,
  ) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const CircuitLines(),
        ScrollablePositionedList.builder(
          itemScrollController: _scroll,
          padding: EdgeInsets.fromLTRB(wide ? 22 : 12, 10, wide ? 22 : 12, 12),
          itemCount: 2 + _exchanges.length * 2 + (_sending ? 2 : 0),
          itemBuilder: (context, index) {
            if (index == 0) return _replyCard(initial, 0, blocked, source: 0);
            if (index == 1) {
              if (_exchanges.isNotEmpty || _sending) {
                return const SizedBox.shrink();
              }
              return Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: ValueListenableBuilder(
                  valueListenable: _draft,
                  builder: (context, value, child) => Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final idea in _starterPrompts)
                        ActionChip(
                          label: Text(idea),
                          onPressed:
                              !blocked &&
                                  (value.text.isEmpty ||
                                      _starterPrompts.contains(value.text))
                              ? () => _fillDraft(idea)
                              : null,
                        ),
                    ],
                  ),
                ),
              );
            }
            final turn = (index - 2) ~/ 2;
            if (turn < _exchanges.length) {
              final exchange = _exchanges[turn];
              return index.isEven
                  ? _StudentCard(
                      exchange.message,
                      onPin: () => _pin(index, exchange.message),
                    )
                  : _replyCard(
                      exchange.reply,
                      turn + 1,
                      blocked,
                      source: index,
                    );
            }
            if (index.isEven) return _StudentCard(_pending ?? '');
            return Padding(
              padding: const EdgeInsets.all(9),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  'La mentora está preparando su respuesta…',
                  style: TextStyle(color: context.colors.onSurfaceVariant),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _immersiveVoice(BuildContext context, Widget studio, bool blocked) {
    return Column(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            child: studio,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
          child: ValueListenableBuilder(
            valueListenable: _draft,
            builder: (context, value, _) {
              final status =
                  _failure ??
                  _voiceNotice ??
                  (_sending ? 'Menthia está preparando su respuesta…' : null);
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (status != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 7),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(status, textAlign: TextAlign.center),
                      ),
                    ),
                  if (value.text.trim().isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        value.text,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 5,
                    children: [
                      TextButton.icon(
                        onPressed: () {
                          setState(() => _immersive = false);
                          if (_exchanges.isNotEmpty || _sending) _toBottom();
                        },
                        icon: const Icon(Icons.chat_outlined),
                        label: Text(
                          value.text.trim().isEmpty
                              ? 'Ver conversación'
                              : 'Editar en el chat',
                        ),
                      ),
                      if (value.text.trim().isNotEmpty)
                        FilledButton.icon(
                          onPressed: blocked ? null : () => _send(),
                          icon: const Icon(Icons.arrow_upward_rounded),
                          label: const Text('Enviar dictado'),
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _composer(BuildContext context, bool blocked) {
    final colors = context.colors;
    final notice =
        _failure ??
        _voiceNotice ??
        (_voiceBusy
            ? _listening
                  ? 'Deteniendo el dictado…'
                  : 'Abriendo el micrófono…'
            : _listening
            ? 'Escuchando. Revisa el dictado antes de enviarlo.'
            : _dictatedDraft && _draft.text.isNotEmpty && _speaking == null
            ? 'Dictado listo para revisar y enviar.'
            : _speaking != null
            ? 'Menthia está leyendo la respuesta.'
            : _interrupted
            ? 'Lectura detenida.'
            : null);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceContainer,
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 9),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (notice != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(2, 2, 2, 5),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    notice,
                    style: TextStyle(
                      fontSize: 12,
                      color: _failure == null
                          ? colors.onSurfaceVariant
                          : colors.error,
                    ),
                  ),
                ),
              ),
            if (_canRetryMic && _voiceNotice != null)
              TextButton.icon(
                onPressed: blocked ? null : _toggleMic,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Reintentar micrófono'),
              )
            else if (_speaking case final index?)
              TextButton.icon(
                onPressed: _speaking == index ? () => _read(index, '') : null,
                icon: const Icon(Icons.stop_rounded, size: 18),
                label: const Text('Detener voz'),
              ),
            Wrap(
              spacing: 8,
              children: [
                ActionChip(
                  label: const Text('Una pista'),
                  avatar: const Icon(Icons.lightbulb_outline, size: 17),
                  onPressed: blocked ? null : () => _send(TurnIntent.hint),
                ),
                if (_hasProposal && _stage != widget.stages.length - 1)
                  ActionChip(
                    label: const Text('Revisar mi idea'),
                    avatar: const Icon(Icons.edit_outlined, size: 17),
                    onPressed: blocked ? null : () => _send(TurnIntent.revise),
                  ),
                if (_exchanges.isNotEmpty)
                  ActionChip(
                    label: const Text('Resumen'),
                    avatar: const Icon(Icons.summarize_outlined, size: 17),
                    onPressed: blocked ? null : _showSummary,
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
              decoration: BoxDecoration(
                color: colors.surfaceContainerHigh,
                border: Border.all(color: colors.outlineVariant),
                borderRadius: BorderRadius.circular(21),
              ),
              child: Row(
                children: [
                  IconButton.filledTonal(
                    tooltip: _listening
                        ? 'Detener el dictado'
                        : 'Dictar con el micrófono',
                    icon: Icon(
                      _listening ? Icons.stop_rounded : Icons.mic_none_rounded,
                    ),
                    onPressed: _sending || _voiceBusy ? null : _toggleMic,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: TextField(
                      controller: _draft,
                      focusNode: _draftFocus,
                      readOnly: blocked,
                      onChanged: (value) {
                        if (value.trim().isEmpty && _dictatedDraft) {
                          setState(() => _dictatedDraft = false);
                        }
                      },
                      maxLines: 2,
                      minLines: 1,
                      keyboardType: TextInputType.multiline,
                      maxLength: 1800,
                      decoration: const InputDecoration(
                        hintText: 'Escribe tu idea…',
                        counterText: '',
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 11,
                        ),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                      ),
                    ),
                  ),
                  const SizedBox(width: 7),
                  ValueListenableBuilder(
                    valueListenable: _draft,
                    builder: (context, value, child) => IconButton.filled(
                      tooltip: 'Enviar mensaje',
                      icon: const Icon(Icons.arrow_upward_rounded),
                      onPressed: blocked || value.text.trim().isEmpty
                          ? null
                          : () => _send(),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _replyCard(
    TutorReply reply,
    int index,
    bool blocked, {
    required int source,
  }) => _TutorCard(
    reply: reply,
    isSpeaking: _speaking == index,
    onPlay: _listening || _voiceBusy ? null : () => _read(index, reply.spoken),
    onPin: () => _pin(source, reply.content),
    onAction: blocked
        ? null
        : (instruction) {
            final excerpt = String.fromCharCodes(reply.spoken.runes.take(320));
            unawaited(
              _sendMessage(
                TurnIntent.dialogue,
                quickAction: '$instruction Sobre este pasaje: «$excerpt»',
              ),
            );
          },
  );
}

enum _SummaryAction { save, question, transfer }

const _hintRequest = 'Quiero una pista para continuar.';
const _revisionRequest = 'Quiero revisar mi propuesta inicial.';

class _VoiceStudio extends StatelessWidget {
  const _VoiceStudio({
    required this.mode,
    required this.voice,
    required this.isReading,
    required this.isListening,
    required this.lightweight,
    required this.voiceMode,
    required this.immersive,
    required this.onSettings,
    required this.onChangeMode,
    this.onRead,
    this.onMic,
  });

  final AvatarMode mode;
  final VoiceTools voice;
  final bool isReading, isListening, lightweight, voiceMode;
  final bool immersive;
  final VoidCallback onSettings, onChangeMode;
  final VoidCallback? onRead, onMic;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      border: Border.all(color: context.colors.outlineVariant),
      borderRadius: BorderRadius.circular(17),
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Stack(
        fit: StackFit.expand,
        children: [
          SocratesStage(
            mode: mode,
            speech: voice.motion,
            lightweight: lightweight,
          ),
          Positioned.fill(
            child: ListenableBuilder(
              listenable: voice.motion,
              builder: (context, _) {
                final state = voice.motion.active ? AvatarMode.speaking : mode;
                final active =
                    state == AvatarMode.speaking ||
                    state == AvatarMode.listening ||
                    state == AvatarMode.thinking;
                return CircuitLines(
                  emphasis: active ? .86 : .54,
                  aroundPortrait: true,
                  halo: immersive && active ? state.light : null,
                  incoming: switch (state) {
                    AvatarMode.listening => true,
                    AvatarMode.speaking => false,
                    _ => null,
                  },
                  reducedMotion: lightweight,
                );
              },
            ),
          ),
          Positioned(
            right: 6,
            top: 6,
            child: IconButton(
              tooltip: 'Configurar la mentora',
              style: IconButton.styleFrom(
                backgroundColor: context.colors.surfaceContainer.withValues(
                  alpha: .83,
                ),
                foregroundColor: context.colors.onSurface,
              ),
              icon: const Icon(Icons.tune_rounded, size: 19),
              onPressed: onSettings,
            ),
          ),
          Positioned(
            bottom: 8,
            left: 8,
            right: 8,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListenableBuilder(
                  listenable: voice.motion,
                  builder: (context, _) {
                    final caption = voice.motion.caption;
                    if (caption.isEmpty) return const SizedBox.shrink();
                    return Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: context.colors.surfaceContainer.withValues(
                          alpha: .88,
                        ),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        caption,
                        textAlign: TextAlign.center,
                        maxLines: immersive ? 4 : 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: context.colors.onSurface,
                          fontSize: immersive ? 16 : 12,
                          height: 1.2,
                        ),
                      ),
                    );
                  },
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: context.colors.surfaceContainer.withValues(
                      alpha: .88,
                    ),
                    borderRadius: BorderRadius.circular(32),
                    border: Border.all(color: context.colors.outlineVariant),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 2,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: isReading
                              ? 'Interrumpir la voz'
                              : 'Escuchar a la mentora',
                          color: isReading
                              ? const Color(0xFFFF6572)
                              : context.colors.onSurface,
                          icon: Icon(
                            isReading
                                ? Icons.stop_rounded
                                : Icons.volume_up_outlined,
                            size: 20,
                          ),
                          onPressed: onRead,
                        ),
                        IconButton.filled(
                          tooltip: isListening
                              ? 'Detener micrófono'
                              : 'Hablar con la mentora',
                          style: IconButton.styleFrom(
                            backgroundColor: context.colors.primary,
                            foregroundColor: context.colors.onPrimary,
                            minimumSize: immersive
                                ? const Size.square(64)
                                : null,
                          ),
                          icon: Icon(
                            isListening
                                ? Icons.mic_off_rounded
                                : Icons.mic_rounded,
                            size: 22,
                          ),
                          onPressed: onMic,
                        ),
                        IconButton(
                          tooltip: voiceMode
                              ? 'Cambiar a modo texto'
                              : 'Cambiar a modo voz',
                          color: voiceMode
                              ? context.colors.primary
                              : context.colors.onSurface,
                          icon: Icon(
                            voiceMode
                                ? Icons.graphic_eq_rounded
                                : Icons.keyboard_outlined,
                            size: 20,
                          ),
                          onPressed: onChangeMode,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _CasePanel extends StatelessWidget {
  const _CasePanel({
    required this.studyCase,
    required this.stages,
    required this.stage,
  });
  final StudyCase studyCase;
  final List<String> stages;
  final int stage;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: colors.surfaceContainer,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            studyCase.skill,
            style: TextStyle(
              color: colors.secondary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(studyCase.title, style: context.typography.titleLarge),
          const SizedBox(height: 11),
          Text(studyCase.brief),
          const SizedBox(height: 8),
          Text(
            'Tu objetivo: ${studyCase.deliverable}',
            style: TextStyle(color: colors.onSurfaceVariant),
          ),
          const Divider(height: 24),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              for (final (index, label) in stages.indexed)
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: index == stage
                        ? colors.primaryContainer
                        : colors.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 5,
                    ),
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: index == stage
                            ? FontWeight.w700
                            : FontWeight.w400,
                        color: index == stage
                            ? colors.onPrimaryContainer
                            : colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TutorCard extends StatelessWidget {
  const _TutorCard({
    required this.reply,
    required this.isSpeaking,
    this.onPlay,
    this.onPin,
    this.onAction,
  });
  final TutorReply reply;
  final bool isSpeaking;
  final VoidCallback? onPlay;
  final VoidCallback? onPin;
  final ValueChanged<String>? onAction;
  static const _actions = [
    (
      'Dame un ejemplo',
      'Dame un ejemplo concreto relacionado con esta intervención.',
    ),
    (
      'Cuestiona mi idea',
      'Señala un supuesto concreto de mi planteamiento y formula una pregunta para ponerlo a prueba.',
    ),
    (
      'Ponme a prueba',
      'Crea una pregunta breve de práctica y espera mi respuesta antes de mostrar la solución.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 620),
        decoration: BoxDecoration(
          color: colors.surfaceContainer,
          border: Border.all(
            color: isSpeaking ? colors.primary : colors.outlineVariant,
          ),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(7),
            topRight: Radius.circular(18),
            bottomLeft: Radius.circular(18),
            bottomRight: Radius.circular(18),
          ),
        ),
        padding: const EdgeInsets.fromLTRB(13, 3, 9, 12),
        margin: const EdgeInsets.only(bottom: 10, right: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const MenthiaMark(size: 25),
                const SizedBox(width: 7),
                const Expanded(
                  child: Text(
                    'Menthia',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  tooltip: isSpeaking ? 'Detener lectura' : 'Escuchar turno',
                  onPressed: onPlay,
                  icon: Icon(
                    isSpeaking
                        ? Icons.stop_circle_outlined
                        : Icons.volume_up_outlined,
                    color: colors.primary,
                    size: 20,
                  ),
                ),
                IconButton(
                  tooltip: 'Añadir al mapa',
                  onPressed: onPin,
                  icon: const Icon(Icons.bookmark_add_outlined, size: 20),
                ),
              ],
            ),
            if (reply.feedback.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  reply.feedback,
                  style: TextStyle(color: colors.onSurfaceVariant),
                ),
              ),
            if (reply.body.isNotEmpty)
              Padding(
                padding: EdgeInsets.only(
                  bottom: reply.question.isEmpty ? 0 : 12,
                ),
                child: MarkdownBody(
                  data: reply.body,
                  selectable: true,
                  forceStrutHeight: false,
                  imageBuilder: (uri, title, alt) => Text(alt ?? title ?? ''),
                ),
              ),
            if (reply.question.isNotEmpty)
              SelectableText(
                reply.question,
                style: TextStyle(
                  color: colors.onSurface,
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  height: 1.38,
                ),
              ),
            if (reply.sourceLabel case final source?)
              Padding(
                padding: const EdgeInsets.only(top: 7),
                child: Text(
                  source,
                  style: TextStyle(
                    fontSize: 12,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 7,
              runSpacing: 2,
              children: [
                for (final (label, instruction) in _actions)
                  ActionChip(
                    label: Text(label),
                    onPressed: onAction == null
                        ? null
                        : () => onAction!(instruction),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StudentCard extends StatelessWidget {
  const _StudentCard(this.message, {this.onPin});
  final String message;
  final VoidCallback? onPin;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerRight,
    child: Container(
      constraints: const BoxConstraints(maxWidth: 520),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      margin: const EdgeInsets.only(bottom: 10, left: 26),
      decoration: BoxDecoration(
        color: context.colors.primaryContainer,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(16),
          topRight: Radius.circular(7),
          bottomLeft: Radius.circular(16),
          bottomRight: Radius.circular(16),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          SelectableText(
            message,
            style: TextStyle(color: context.colors.onPrimaryContainer),
          ),
          if (onPin != null)
            TextButton.icon(
              onPressed: onPin,
              icon: const Icon(Icons.bookmark_add_outlined, size: 18),
              label: const Text('Añadir al mapa'),
            ),
        ],
      ),
    ),
  );
}
