import 'package:material_ui/material_ui.dart';

import 'avatar.dart';
import 'conversation.dart';
import 'design.dart';
import 'tutor.dart';

class AccountPage extends StatefulWidget {
  const AccountPage({super.key, required this.client});
  final TutorClient client;

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _register = false;
  bool _obscure = true;
  bool _busy = false;
  String? _notice;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _notice = null;
    });
    try {
      final signedIn = await widget.client.authenticate(
        _email.text.trim(),
        _password.text,
        name: _register ? _name.text.trim() : null,
      );
      if (!mounted) return;
      _password.clear();
      if (!signedIn) {
        setState(() {
          _register = false;
          _notice =
              'Revisa tu correo y confirma el registro antes de iniciar sesión.';
        });
      }
    } on TutorFailure catch (error) {
      if (mounted) setState(() => _notice = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final label = _register ? 'Crear cuenta' : 'Iniciar sesión';
    return Scaffold(
      body: PearlBackdrop(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1050),
                child: LayoutBuilder(
                  builder: (context, bounds) {
                    final wide = bounds.maxWidth >= 750;
                    final form = Padding(
                      padding: EdgeInsets.all(wide ? 34 : 20),
                      child: AutofillGroup(
                        child: Form(
                          key: _form,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Align(
                                alignment: Alignment.centerLeft,
                                child: MenthiaMark(size: 46),
                              ),
                              const SizedBox(height: 14),
                              Text(
                                'Menthia',
                                style: context.typography.titleMedium?.copyWith(
                                  color: colors.primary,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                label,
                                style: context.typography.displaySmall
                                    ?.copyWith(
                                      fontSize: wide ? 44 : 35,
                                      letterSpacing: -1.75,
                                    ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Accede a tus conversaciones de Menthia.',
                                style: TextStyle(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 22),
                              if (_register) ...[
                                TextFormField(
                                  controller: _name,
                                  enabled: !_busy,
                                  maxLength: 80,
                                  autofillHints: const [AutofillHints.name],
                                  textInputAction: TextInputAction.next,
                                  decoration: const InputDecoration(
                                    labelText: 'Nombre',
                                    counterText: '',
                                  ),
                                  validator: (value) =>
                                      value == null || value.trim().isEmpty
                                      ? 'Escribe tu nombre.'
                                      : null,
                                ),
                                const SizedBox(height: 12),
                              ],
                              TextFormField(
                                controller: _email,
                                enabled: !_busy,
                                maxLength: 254,
                                keyboardType: TextInputType.emailAddress,
                                autocorrect: false,
                                autofillHints: const [AutofillHints.email],
                                textInputAction: TextInputAction.next,
                                decoration: const InputDecoration(
                                  labelText: 'Correo electrónico',
                                  counterText: '',
                                ),
                                validator: (value) =>
                                    value == null || !value.trim().contains('@')
                                    ? 'Escribe un correo válido.'
                                    : null,
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _password,
                                enabled: !_busy,
                                maxLength: 128,
                                obscureText: _obscure,
                                autocorrect: false,
                                enableSuggestions: false,
                                onFieldSubmitted: (_) => _submit(),
                                autofillHints: [
                                  _register
                                      ? AutofillHints.newPassword
                                      : AutofillHints.password,
                                ],
                                decoration: InputDecoration(
                                  labelText: 'Contraseña',
                                  counterText: '',
                                  suffixIcon: IconButton(
                                    tooltip: _obscure
                                        ? 'Mostrar contraseña'
                                        : 'Ocultar contraseña',
                                    icon: Icon(
                                      _obscure
                                          ? Icons.visibility_outlined
                                          : Icons.visibility_off_outlined,
                                    ),
                                    onPressed: () =>
                                        setState(() => _obscure = !_obscure),
                                  ),
                                ),
                                validator: (value) {
                                  if (value == null || value.isEmpty) {
                                    return 'Escribe tu contraseña.';
                                  }
                                  if (_register && value.length < 8) {
                                    return 'Usa al menos 8 caracteres.';
                                  }
                                  return null;
                                },
                              ),
                              if (_notice case final notice?)
                                Padding(
                                  padding: const EdgeInsets.only(top: 12),
                                  child: Semantics(
                                    liveRegion: true,
                                    child: Text(notice),
                                  ),
                                ),
                              const SizedBox(height: 18),
                              FilledButton(
                                onPressed: _busy ? null : _submit,
                                child: Text(_busy ? 'Un momento…' : label),
                              ),
                              TextButton(
                                onPressed: _busy
                                    ? null
                                    : () => setState(() {
                                        _register = !_register;
                                        _notice = null;
                                        _password.clear();
                                        _obscure = true;
                                      }),
                                child: Text(
                                  _register
                                      ? 'Ya tengo una cuenta'
                                      : 'Crear una cuenta',
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                    const portrait = MentorPortrait();
                    return FrostedPanel(
                      radius: 32,
                      child: wide
                          ? Row(
                              children: [
                                const Expanded(
                                  flex: 6,
                                  child: SizedBox(height: 570, child: portrait),
                                ),
                                Expanded(flex: 5, child: form),
                              ],
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const SizedBox(height: 215, child: portrait),
                                form,
                              ],
                            ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key, required this.client, required this.catalog});
  final TutorClient client;
  final Casebook catalog;
  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  late Future<List<SavedConversation>> _history = widget.client.history();
  String? _busy;

  void _refresh() => setState(() => _history = widget.client.history());

  Future<void> _open(SavedConversation entry) async {
    setState(() => _busy = entry.id);
    try {
      final saved = await widget.client.conversation(entry.id);
      if (!mounted) return;
      final studyCase = [
        widget.catalog.free,
        ...widget.catalog.cases,
      ].where((item) => item.id == saved.caseId).firstOrNull;
      if (studyCase == null) {
        throw const TutorFailure('Este caso ya no está disponible.');
      }
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => Conversation(
            studyCase: studyCase,
            stages: widget.catalog.stages,
            client: widget.client,
            saved: saved,
          ),
        ),
      );
      if (mounted) _refresh();
    } catch (error) {
      if (mounted) _showError(error);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _remove(SavedConversation entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Eliminar conversación'),
        content: Text('Se borrará el historial de «${entry.title}».'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _busy = entry.id);
    try {
      await widget.client.removeConversation(entry.id);
      if (mounted) _refresh();
    } catch (error) {
      if (mounted) _showError(error);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  void _showError(Object error) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          error is TutorFailure
              ? error.message
              : 'No se pudo cargar la conversación.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Mis conversaciones'),
      actions: [
        IconButton(
          tooltip: 'Actualizar',
          icon: const Icon(Icons.refresh),
          onPressed: _busy == null ? _refresh : null,
        ),
      ],
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: FutureBuilder<List<SavedConversation>>(
          future: _history,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(
                child: FilledButton.icon(
                  onPressed: _refresh,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Reintentar historial'),
                ),
              );
            }
            final entries = snapshot.data!;
            if (entries.isEmpty) {
              return const Center(
                child: Text(
                  'Tus conversaciones aparecerán aquí al enviar un mensaje.',
                ),
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: entries.length,
              separatorBuilder: (context, index) => const Divider(),
              itemBuilder: (context, index) {
                final entry = entries[index];
                return ListTile(
                  leading: const Icon(Icons.forum_outlined),
                  title: Text(entry.title),
                  subtitle: Text(
                    '${entry.version} ${entry.version == 1 ? 'turno' : 'turnos'}',
                  ),
                  onTap: _busy == null ? () => _open(entry) : null,
                  trailing: IconButton(
                    tooltip: 'Eliminar conversación',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: _busy == null ? () => _remove(entry) : null,
                  ),
                );
              },
            );
          },
        ),
      ),
    ),
  );
}
