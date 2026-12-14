part of 'main.dart';

typedef LandingEntry = ({StudyCase studyCase, bool voice});

class Library extends StatefulWidget {
  const Library({
    super.key,
    required this.catalog,
    required this.client,
    required this.onTheme,
    required this.onLogin,
    this.initialEntry,
    this.onInitialEntryOpened,
  });

  final Casebook catalog;
  final TutorClient client;
  final VoidCallback onTheme;
  final void Function(BuildContext, LandingEntry?) onLogin;
  final LandingEntry? initialEntry;
  final VoidCallback? onInitialEntryOpened;

  @override
  State<Library> createState() => _LibraryState();
}

class _LibraryState extends State<Library> {
  final _scroll = ScrollController();
  final _home = GlobalKey();
  final _method = GlobalKey();
  final _cases = GlobalKey();

  @override
  void initState() {
    super.initState();
    if (widget.initialEntry case final entry?) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        widget.onInitialEntryOpened?.call();
        _open(entry.studyCase, voice: entry.voice);
      });
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _jump(GlobalKey section) {
    final target = section.currentContext;
    if (target == null) return;
    Scrollable.ensureVisible(
      target,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 440),
      curve: Curves.easeOutCubic,
    );
  }

  void _open(StudyCase studyCase, {bool voice = false}) {
    final client = widget.client;
    if (client.requiresLogin && !client.signedIn) {
      widget.onLogin(context, (studyCase: studyCase, voice: voice));
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Conversation(
          studyCase: studyCase,
          stages: widget.catalog.stages,
          client: client,
          startInVoiceMode: voice,
        ),
      ),
    );
  }

  void _history() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) =>
          HistoryPage(client: widget.client, catalog: widget.catalog),
    ),
  );

  void _notebook() {
    final client = widget.client;
    if (client.requiresLogin && !client.signedIn) {
      widget.onLogin(context, null);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (page) => LearningBookPage(
          store: LearningStore(client),
          onPractice: (note) async {
            final book = widget.catalog;
            final selected =
                [
                  book.free,
                  ...book.cases,
                ].where((item) => item.id == note.caseId).firstOrNull ??
                book.free;
            await Navigator.of(page).push(
              MaterialPageRoute<void>(
                builder: (_) => Conversation(
                  studyCase: selected,
                  stages: book.stages,
                  client: client,
                  initialDraft: note.question,
                  practiceNote: note,
                ),
              ),
            );
          },
          onResume: (note) async {
            final book = widget.catalog;
            final selected =
                [
                  book.free,
                  ...book.cases,
                ].where((item) => item.id == note.caseId).firstOrNull ??
                book.free;
            final id = note.conversationId;
            SavedConversation? saved;
            if (id != null && client.signedIn) {
              saved = await client.conversation(id);
            }
            if (!page.mounted) return;
            await Navigator.of(page).push(
              MaterialPageRoute<void>(
                builder: (_) => Conversation(
                  studyCase: selected,
                  stages: book.stages,
                  client: client,
                  saved: saved,
                  initialDraft: note.question,
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  void _info() => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Sobre Menthia'),
      content: Text(
        widget.client.isDemo
            ? 'La demostración usa preguntas preparadas. El micrófono y el altavoz dependen del servicio de voz del dispositivo.'
            : 'El servidor y OpenRouter procesan el texto que envías y el contexto reciente. Evita escribir datos personales. El micrófono y el altavoz usan el servicio de voz del dispositivo.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Entendido'),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final needsLogin = widget.client.requiresLogin && !widget.client.signedIn;
    return Scaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(72),
        child: Material(
          color: colors.surface,
          child: SafeArea(
            bottom: false,
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: colors.outlineVariant),
                ),
              ),
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1280),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: SizedBox(
                      height: 72,
                      child: LayoutBuilder(
                        builder: (context, space) {
                          final standardType =
                              MediaQuery.textScalerOf(context).scale(16) <= 20;
                          final full = space.maxWidth >= 830 && standardType;
                          final dark = colors.brightness == Brightness.dark;
                          final themeTip = dark
                              ? 'Cambiar a tema claro'
                              : 'Cambiar a tema oscuro';
                          return Row(
                            children: [
                              TextButton(
                                key: const ValueKey('navigation-home'),
                                onPressed: () => _jump(_home),
                                style: TextButton.styleFrom(
                                  foregroundColor: colors.onSurface,
                                  padding: EdgeInsets.zero,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Semantics(
                                      label: 'Ir al inicio',
                                      child: const MenthiaMark(size: 31),
                                    ),
                                    if (space.maxWidth >= 530 &&
                                        standardType) ...[
                                      const SizedBox(width: 10),
                                      const Text(
                                        'Menthia',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const Spacer(),
                              if (full) ...[
                                TextButton(
                                  onPressed: () => _jump(_home),
                                  child: const Text('Inicio'),
                                ),
                                TextButton(
                                  onPressed: () => _jump(_method),
                                  child: const Text('Método'),
                                ),
                                TextButton(
                                  onPressed: () => _jump(_cases),
                                  child: const Text('Casos'),
                                ),
                                const SizedBox(width: 12),
                                if (widget.client.signedIn)
                                  IconButton(
                                    tooltip: 'Historial',
                                    onPressed: _history,
                                    icon: const Icon(Icons.history),
                                  ),
                              ],
                              IconButton(
                                tooltip: themeTip,
                                onPressed: widget.onTheme,
                                icon: Icon(
                                  dark
                                      ? Icons.light_mode_outlined
                                      : Icons.dark_mode_outlined,
                                ),
                              ),
                              PopupMenuButton<String>(
                                tooltip: 'Menú',
                                onSelected: (entry) async {
                                  switch (entry) {
                                    case 'home':
                                      _jump(_home);
                                    case 'method':
                                      _jump(_method);
                                    case 'cases':
                                      _jump(_cases);
                                    case 'history':
                                      _history();
                                    case 'notebook':
                                      _notebook();
                                    case 'info':
                                      _info();
                                    case 'logout':
                                      try {
                                        await widget.client.signOut();
                                      } on TutorFailure {
                                        /* Local session cleared. */
                                      }
                                  }
                                },
                                itemBuilder: (context) => [
                                  if (!full) ...const [
                                    PopupMenuItem(
                                      value: 'home',
                                      child: Text('Inicio'),
                                    ),
                                    PopupMenuItem(
                                      value: 'method',
                                      child: Text('Método'),
                                    ),
                                    PopupMenuItem(
                                      value: 'cases',
                                      child: Text('Casos'),
                                    ),
                                  ],
                                  if (widget.client.signedIn) ...[
                                    if (!full)
                                      const PopupMenuItem(
                                        value: 'history',
                                        child: Text('Historial'),
                                      ),
                                    const PopupMenuItem(
                                      value: 'logout',
                                      child: Text('Cerrar sesión'),
                                    ),
                                  ],
                                  const PopupMenuItem(
                                    value: 'notebook',
                                    child: Text('Cuaderno de aprendizaje'),
                                  ),
                                  const PopupMenuItem(
                                    value: 'info',
                                    child: Text('Acerca de y privacidad'),
                                  ),
                                ],
                              ),
                              const SizedBox(width: 4),
                              ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: space.maxWidth * .51,
                                ),
                                child: FilledButton(
                                  onPressed: needsLogin
                                      ? () => widget.onLogin(context, null)
                                      : () => _open(widget.catalog.free),
                                  child: Text(
                                    needsLogin ? 'Iniciar sesión' : 'Conversar',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, viewport) {
            final gutter = viewport.maxWidth >= 1000 ? 44.0 : 21.0;
            final spacing = viewport.maxWidth >= 900 ? 100.0 : 65.0;
            final cases = widget.catalog.cases;
            return Scrollbar(
              controller: _scroll,
              child: SingleChildScrollView(
                controller: _scroll,
                padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 56),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1192),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          key: _home,
                          padding: EdgeInsets.only(
                            top: viewport.maxWidth >= 900 ? 46 : 30,
                          ),
                          child: _EditorialHero(
                            scroll: _scroll,
                            onText: () => _open(widget.catalog.free),
                            onVoice: () =>
                                _open(widget.catalog.free, voice: true),
                            onCases: () => _jump(_cases),
                          ),
                        ),
                        SizedBox(height: spacing),
                        _ScrollReveal(
                          key: _method,
                          scroll: _scroll,
                          child: const _MethodSection(),
                        ),
                        SizedBox(height: spacing),
                        _ScrollReveal(
                          key: _cases,
                          scroll: _scroll,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const _SectionHeading(
                                title: 'Casos de práctica',
                                description:
                                    'Elige un problema de Ingeniería de Sistemas y pon a prueba tu razonamiento.',
                              ),
                              const SizedBox(height: 26),
                              _Bento(cases: cases, onOpen: _open),
                            ],
                          ),
                        ),
                        SizedBox(height: spacing * .62),
                        const Divider(height: 1),
                        const SizedBox(height: 18),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Menthia',
                                style: context.typography.titleMedium,
                              ),
                            ),
                            TextButton(
                              onPressed: _info,
                              child: const Text('Privacidad'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

TextStyle _editorial(BuildContext context, double size) => TextStyle(
  fontFamily: 'Georgia',
  fontFamilyFallback: const ['Times New Roman', 'serif'],
  color: context.colors.onSurface,
  fontWeight: FontWeight.w500,
  fontSize: size,
  height: 1.04,
  letterSpacing: -size * .033,
);

class _EditorialHero extends StatelessWidget {
  const _EditorialHero({
    required this.scroll,
    required this.onText,
    required this.onVoice,
    required this.onCases,
  });
  final ScrollController scroll;
  final VoidCallback onText, onVoice, onCases;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final split =
          bounds.maxWidth >= 815 &&
          MediaQuery.textScalerOf(context).scale(16) <= 20;
      final dark = context.colors.brightness == Brightness.dark;
      final reduced = MediaQuery.disableAnimationsOf(context);
      final portrait = SizedBox(
        key: const ValueKey('retrato-secuencia'),
        height: split ? 530 : (bounds.maxWidth * .87).clamp(255.0, 400.0),
        width: double.infinity,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(30),
            boxShadow: pearlShadows(context),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(29),
            child: AnimatedBuilder(
              animation: scroll,
              builder: (context, _) {
                final progress = !reduced && scroll.hasClients
                    ? (scroll.offset / (split ? 410 : 320)).clamp(0.0, 1.0)
                    : 0.0;
                return PortraitStage(
                  economy: true,
                  interactive: false,
                  sequenceFrame: reduced
                      ? null
                      : (progress * PortraitStage.lastSequenceFrame).round(),
                );
              },
            ),
          ),
        ),
      );
      final lead = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            split ? 'Mentoría socrática' : 'Menthia, tu mentora socrática',
            style: context.typography.titleMedium?.copyWith(
              color: context.colors.primary,
            ),
          ),
          const SizedBox(height: 16),
          Semantics(
            header: true,
            headingLevel: 1,
            child: Text(
              'Piensa en\nvoz alta.',
              style: _editorial(
                context,
                split
                    ? 82
                    : bounds.maxWidth < 340
                    ? 48
                    : 57,
              ),
            ),
          ),
          const SizedBox(height: 21),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 435),
            child: Text(
              'Conversa con una mentora que te ayuda a examinar tus ideas, formular mejores preguntas y contrastar tus argumentos.',
              style: TextStyle(
                fontSize: 17,
                height: 1.55,
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 30),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                onPressed: onText,
                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                label: const Text('Empezar por texto'),
              ),
              OutlinedButton.icon(
                onPressed: onVoice,
                icon: const Icon(Icons.mic_none_rounded, size: 19),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  side: BorderSide(
                    color: dark
                        ? context.colors.outline
                        : context.colors.outlineVariant,
                  ),
                ),
                label: const Text('Conversar por voz'),
              ),
            ],
          ),
          const SizedBox(height: 18),
          TextButton.icon(
            onPressed: onCases,
            icon: const Icon(Icons.arrow_downward_rounded, size: 17),
            label: const Text('Explorar los casos'),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.only(left: 0, right: 12),
            ),
          ),
        ],
      );
      return split
          ? Row(
              children: [
                Expanded(child: lead),
                const SizedBox(width: 34),
                Expanded(child: portrait),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [lead, const SizedBox(height: 21), portrait],
            );
    },
  );
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title, required this.description});
  final String title, description;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(
        header: true,
        headingLevel: 2,
        child: Text(
          title,
          style: _editorial(
            context,
            MediaQuery.sizeOf(context).width >= 850 ? 53 : 41,
          ),
        ),
      ),
      const SizedBox(height: 12),
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 550),
        child: Text(
          description,
          style: TextStyle(
            fontSize: 16,
            height: 1.5,
            color: context.colors.onSurfaceVariant,
          ),
        ),
      ),
    ],
  );
}

class _MethodSection extends StatelessWidget {
  const _MethodSection();

  static const steps = [
    (
      Icons.chat_outlined,
      'Plantea tu idea',
      'Escribe o dicta una duda, una hipótesis o una posible solución.',
    ),
    (
      Icons.manage_search_rounded,
      'Examina la evidencia',
      'La mentora te propone una pregunta, un ejemplo o una explicación según lo que necesites.',
    ),
    (
      Icons.rate_review_outlined,
      'Revisa tu conclusión',
      'Contrasta tus argumentos y reformula lo que sostienes con mejores razones.',
    ),
  ];

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const _SectionHeading(
        title: 'Una forma de pensar',
        description:
            'Usa el diálogo para entender un problema y construir una conclusión propia.',
      ),
      const SizedBox(height: 25),
      LayoutBuilder(
        builder: (context, bounds) {
          final columns =
              bounds.maxWidth >= 765 &&
                  MediaQuery.textScalerOf(context).scale(16) <= 20
              ? 3
              : 1;
          final width = (bounds.maxWidth - 16 * (columns - 1)) / columns;
          return Wrap(
            spacing: 16,
            runSpacing: 12,
            children: [
              for (final (index, (icon, title, description)) in steps.indexed)
                SizedBox(
                  width: width,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(color: context.colors.outlineVariant),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(0, 18, 10, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                icon,
                                size: 22,
                                color: context.colors.primary,
                              ),
                              const SizedBox(width: 12),
                              Text(
                                'Paso ${index + 1}',
                                style: TextStyle(
                                  color: context.colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 13),
                          Text(
                            title,
                            style: context.typography.titleMedium?.copyWith(
                              fontSize: 20,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            description,
                            style: TextStyle(
                              height: 1.5,
                              color: context.colors.onSurfaceVariant,
                            ),
                          ),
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
}

class _Bento extends StatelessWidget {
  const _Bento({required this.cases, required this.onOpen});
  final List<StudyCase> cases;
  final void Function(StudyCase) onOpen;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final largeType = MediaQuery.textScalerOf(context).scale(16) > 20;
      final desktop = bounds.maxWidth >= 855 && !largeType;
      final tablet = bounds.maxWidth >= 580 && !largeType;
      const gap = 14.0;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final (index, item) in cases.indexed)
            SizedBox(
              width: desktop
                  ? switch (index % 5) {
                      0 =>
                        index == cases.length - 1
                            ? bounds.maxWidth
                            : (bounds.maxWidth - gap) * .59,
                      1 => (bounds.maxWidth - gap) * .41 - .1,
                      _ => (bounds.maxWidth - gap * 2) / 3 - .1,
                    }
                  : tablet
                  ? (bounds.maxWidth - gap) / 2
                  : bounds.maxWidth,
              child: _CaseCard(
                item: item,
                index: index,
                featured: desktop && index % 5 < 2,
                onTap: () => onOpen(item),
              ),
            ),
        ],
      );
    },
  );
}

class _CaseCard extends StatelessWidget {
  const _CaseCard({
    required this.item,
    required this.index,
    required this.featured,
    required this.onTap,
  });
  final StudyCase item;
  final int index;
  final bool featured;
  final VoidCallback onTap;
  static const _icons = [
    Icons.print_outlined,
    Icons.wifi_rounded,
    Icons.storage_outlined,
    Icons.insights_outlined,
    Icons.accessibility_new_rounded,
    Icons.computer_outlined,
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final highlighted = featured && index % 5 == 0;
    final fill = highlighted
        ? colors.primaryContainer
        : colors.surfaceContainer;
    final ink = highlighted ? colors.onPrimaryContainer : colors.onSurface;
    return Material(
      color: fill,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(featured ? 23 : 18),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.all(featured ? 27 : 20),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: featured ? 144 : 110),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Icon(
                      _icons[index % _icons.length],
                      size: featured ? 28 : 22,
                      color: ink,
                    ),
                    Icon(Icons.arrow_forward_rounded, color: ink, size: 19),
                  ],
                ),
                SizedBox(height: featured ? 22 : 17),
                Text(
                  item.title,
                  style: featured
                      ? _editorial(context, 32).copyWith(color: ink)
                      : context.typography.titleMedium?.copyWith(color: ink),
                ),
                const SizedBox(height: 7),
                Text(
                  item.skill,
                  style: TextStyle(
                    color: highlighted ? ink : colors.onSurfaceVariant,
                  ),
                ),
                if (featured) ...[
                  const SizedBox(height: 9),
                  Text(
                    item.deliverable,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: ink),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ScrollReveal extends StatefulWidget {
  const _ScrollReveal({super.key, required this.scroll, required this.child});
  final ScrollController scroll;
  final Widget child;

  @override
  State<_ScrollReveal> createState() => _ScrollRevealState();
}

class _ScrollRevealState extends State<_ScrollReveal> {
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    widget.scroll.addListener(_schedule);
    _schedule();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _schedule();
  }

  void _schedule() {
    if (_shown) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _shown) return;
      final box = context.findRenderObject();
      if (box is! RenderBox || !box.hasSize) return;
      final top = box.localToGlobal(Offset.zero).dy;
      final viewport = MediaQuery.sizeOf(context).height;
      if (MediaQuery.disableAnimationsOf(context) || top < viewport - 36) {
        widget.scroll.removeListener(_schedule);
        setState(() => _shown = true);
      }
    });
  }

  @override
  void dispose() {
    widget.scroll.removeListener(_schedule);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final visible = _shown || MediaQuery.disableAnimationsOf(context);
    const duration = Duration(milliseconds: 330);
    return AnimatedSlide(
      duration: duration,
      curve: Curves.easeOut,
      offset: visible ? Offset.zero : const Offset(0, .035),
      child: AnimatedOpacity(
        duration: duration,
        opacity: visible ? 1 : .32,
        child: widget.child,
      ),
    );
  }
}
