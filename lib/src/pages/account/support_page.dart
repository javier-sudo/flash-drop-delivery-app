import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:uuid/uuid.dart';
import 'package:proyecto_app_delivery_gessof/src/models/api_failure.dart';
import 'package:proyecto_app_delivery_gessof/src/models/support_ticket.dart';
import 'package:proyecto_app_delivery_gessof/src/providers/app_provider.dart';
import 'package:proyecto_app_delivery_gessof/src/utils/support_errors.dart';

class SupportPage extends StatefulWidget {
  const SupportPage({
    super.key,
    required this.role,
    this.orderId,
    this.provider,
  });
  final String role;
  final Object? orderId;
  final AppProvider? provider;

  @override
  State<SupportPage> createState() => _SupportPageState();
}

class _SupportPageState extends State<SupportPage> with WidgetsBindingObserver {
  late final _api =
      widget.provider ??
      (Get.isRegistered<AppProvider>()
          ? Get.find<AppProvider>()
          : AppProvider());
  final _tickets = <Map<String, dynamic>>[];
  bool _busy = false;
  bool _more = true;
  bool _retryReset = true;
  int _page = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load(reset: true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load(reset: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _load({bool reset = false}) async {
    if (_busy) return;
    _retryReset = reset;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final next = reset ? 0 : _page;
      final rows = await _api.getSupportTickets(page: next);
      if (!mounted) return;
      setState(() {
        if (reset) _tickets.clear();
        final ids = _tickets.map((t) => t['id']).toSet();
        _tickets.addAll(rows.where((t) => ids.add(t['id'])));
        _more = rows.length == 20;
        _page = next + 1;
      });
    } catch (error) {
      if (mounted) setState(() => _error = supportErrorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(int id) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            SupportTicketPage(id: id, provider: _api, role: widget.role),
      ),
    );
    if (mounted) await _load(reset: true);
  }

  Future<void> _create() async {
    final id = await Navigator.of(context).push<int>(
      MaterialPageRoute<int>(
        builder: (_) => _NewReportPage(
          provider: _api,
          role: widget.role,
          orderId: widget.orderId,
        ),
      ),
    );
    if (!mounted) return;
    if (id != null) {
      await _open(id);
    } else {
      await _load(reset: true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Mis reportes'),
      actions: [
        IconButton(
          tooltip: 'Actualizar reportes',
          onPressed: _busy ? null : () => _load(reset: true),
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: _create,
      icon: const Icon(Icons.add),
      label: const Text('Nuevo reporte'),
    ),
    body: RefreshIndicator(
      onRefresh: () => _load(reset: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
        children: [
          if (_busy) const LinearProgressIndicator(),
          if (_error != null)
            _ErrorMessage(
              text: _error!,
              onRetry: () => _load(reset: _retryReset),
            ),
          if (!_busy && _error == null && _tickets.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 64),
              child: Text(
                'Aún no tienes reportes.',
                textAlign: TextAlign.center,
              ),
            ),
          for (final ticket in _tickets) ...[
            ListTile(
              contentPadding: const EdgeInsets.symmetric(vertical: 8),
              leading: const Icon(Icons.support_agent),
              title: Text('${ticket['code'] ?? 'Reporte ${ticket['id']}'}'),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(SupportCategory.labelFor(ticket['category'])),
                  Text(supportStatusLabel(ticket['status'])),
                  Text('Creado: ${supportDateLabel(ticket['createdAt'])}'),
                  if (ticket['orderCode'] != null)
                    Text('${ticket['orderCode']}'),
                  if (ticket['status'] == 'ESPERANDO_USUARIO')
                    const _SupportResponseHint(),
                ],
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _open((ticket['id'] as num).toInt()),
            ),
            const Divider(height: 1),
          ],
          if (_more && !_busy && _error == null && _tickets.isNotEmpty)
            TextButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.expand_more),
              label: const Text('Cargar más'),
            ),
        ],
      ),
    ),
  );
}

class _NewReportPage extends StatefulWidget {
  const _NewReportPage({
    required this.provider,
    required this.role,
    this.orderId,
  });
  final AppProvider provider;
  final String role;
  final Object? orderId;
  @override
  State<_NewReportPage> createState() => _NewReportPageState();
}

class _NewReportPageState extends State<_NewReportPage> {
  final _form = GlobalKey<FormState>();
  final _description = TextEditingController();
  late final _order = TextEditingController(
    text: widget.orderId?.toString() ?? '',
  );
  SupportCategory? _category;
  String? _lastPayload;
  String _key = const Uuid().v4();
  String? _error;
  bool _busy = false;
  @override
  void dispose() {
    _description.dispose();
    _order.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_busy || !_form.currentState!.validate()) return;
    final payload =
        '${_category!.code}\n${_order.text.trim()}\n${_description.text.trim()}';
    // Keep the same key after a lost response; changed content is a new attempt.
    if (_lastPayload != null && _lastPayload != payload) {
      _key = const Uuid().v4();
    }
    _lastPayload = payload;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final ticket = await widget.provider.createSupportTicket(
        role: widget.role,
        category: _category!.code,
        description: _description.text,
        orderId: supportOrderReference(_order.text),
        idempotencyKey: _key,
      );
      if (mounted) Navigator.pop(context, (ticket['id'] as num).toInt());
    } catch (error) {
      final existing = error is ApiFailure && error.response.statusCode == 409
          ? error.response.existingTicketId
          : null;
      if (mounted && existing != null && existing > 0) {
        Navigator.pop(context, existing);
        return;
      }
      if (mounted) {
        setState(
          () => _error = supportErrorMessage(
            error,
            operation: SupportOperation.create,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Nuevo reporte')),
    body: Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          DropdownButtonFormField<SupportCategory>(
            isExpanded: true,
            itemHeight: null,
            decoration: const InputDecoration(labelText: 'Motivo'),
            items: [
              for (final c in SupportCategory.forRole(widget.role))
                DropdownMenuItem(value: c, child: Text(c.label)),
            ],
            onChanged: _busy
                ? null
                : (value) => setState(() => _category = value),
            validator: (value) =>
                value == null ? 'Selecciona un motivo.' : null,
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _order,
            enabled: !_busy,
            keyboardType: TextInputType.text,
            decoration: InputDecoration(
              labelText: _category?.requiresOrder == true
                  ? 'Número de pedido'
                  : 'Número de pedido (opcional)',
            ),
            validator: (value) {
              final text = (value ?? '').trim();
              if (text.isEmpty && _category?.requiresOrder != true) return null;
              return supportOrderReference(text) != null
                  ? null
                  : 'Ingresa el número del pedido.';
            },
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _description,
            enabled: !_busy,
            minLines: 4,
            maxLines: 8,
            maxLength: 1000,
            decoration: const InputDecoration(
              labelText: 'Qué ocurrió',
              alignLabelWithHint: true,
            ),
            validator: validateSupportText,
          ),
          const Text(
            'No incluyas contraseñas, datos de tarjeta ni tu código de entrega.',
          ),
          if (_category?.code == 'SEGURIDAD')
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Text(
                'Si hay peligro inmediato, contacta a los servicios de emergencia. Este reporte no reemplaza su atención.',
              ),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _busy ? null : _send,
            icon: const Icon(Icons.send_outlined),
            label: Text(_busy ? 'Enviando…' : 'Enviar reporte'),
          ),
        ],
      ),
    ),
  );
}

class SupportTicketPage extends StatefulWidget {
  const SupportTicketPage({
    super.key,
    required this.id,
    required this.provider,
    this.role,
  });
  final int id;
  final AppProvider provider;
  final String? role;
  @override
  State<SupportTicketPage> createState() => _SupportTicketPageState();
}

class _SupportTicketPageState extends State<SupportTicketPage>
    with WidgetsBindingObserver {
  Map<String, dynamic>? _ticket;
  final _message = TextEditingController();
  bool _loading = false;
  bool _sending = false;
  bool _uncertain = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _load();
    }
  }

  @override
  void dispose() {
    _message.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _load({bool preserveError = false}) async {
    if (_loading || _sending) return;
    setState(() => _loading = true);
    try {
      final ticket = await widget.provider.getSupportTicket(widget.id);
      if (mounted) {
        setState(() {
          _ticket = ticket;
          if (!_uncertain && !preserveError) _error = null;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = supportErrorMessage(error);
          if (error is ApiFailure && error.response.statusCode == 404) {
            _ticket = null;
          }
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _reply() async {
    if (_sending || _loading || _uncertain) return;
    final invalid = validateSupportText(_message.text, minimum: 2);
    if (invalid != null) {
      setState(() => _error = invalid);
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    var reconcile = false;
    try {
      final ticket = await widget.provider.replySupportTicket(
        widget.id,
        _message.text,
      );
      if (!mounted) return;
      setState(() {
        _ticket = ticket;
        _message.clear();
      });
    } catch (error) {
      if (!mounted) return;
      final code = error is ApiFailure ? error.response.statusCode : null;
      setState(() {
        _uncertain = code == null || code >= 500;
        _error = _uncertain
            ? 'No pudimos confirmar el envío. Actualiza y revisa los mensajes antes de volver a enviar.'
            : supportErrorMessage(error, operation: SupportOperation.reply);
      });
      reconcile = true;
    } finally {
      if (mounted) setState(() => _sending = false);
    }
    if (mounted && reconcile) await _load(preserveError: true);
  }

  Future<void> _newReport() async {
    final role = widget.role;
    if (role == null) return;
    final id = await Navigator.of(context).push<int>(
      MaterialPageRoute<int>(
        builder: (_) => _NewReportPage(
          provider: widget.provider,
          role: role,
          orderId: _ticket?['orderId'],
        ),
      ),
    );
    if (!mounted || id == null) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) =>
            SupportTicketPage(id: id, provider: widget.provider, role: role),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ticket = _ticket;
    return Scaffold(
      appBar: AppBar(
        title: Text('${ticket?['code'] ?? 'Reporte'}'),
        actions: [
          IconButton(
            tooltip: 'Actualizar conversación',
            onPressed: _loading || _sending ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20),
          children: [
            if (_loading) const LinearProgressIndicator(),
            if (_error != null) _ErrorMessage(text: _error!, onRetry: _load),
            if (ticket != null) ...[
              Text(
                supportStatusLabel(ticket['status']),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text(SupportCategory.labelFor(ticket['category'])),
              Text('Creado: ${supportDateLabel(ticket['createdAt'])}'),
              if (ticket['status'] == 'ESPERANDO_USUARIO')
                const _SupportResponseHint(),
              if (ticket['orderCode'] != null)
                Text('Pedido ${ticket['orderCode']}'),
              const SizedBox(height: 16),
              Text('${ticket['description'] ?? ''}'),
              if (ticket['resolutionSummary'] != null) ...[
                const Divider(height: 32),
                const Text(
                  'Resolución',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                Text('${ticket['resolutionSummary']}'),
              ],
              const Divider(height: 32),
              for (final raw in ticket['messages'] as List? ?? [])
                Padding(
                  padding: const EdgeInsets.only(bottom: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        raw['fromSupport'] == true ? 'Soporte' : 'Tú',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text('${raw['body'] ?? ''}'),
                      Text(
                        supportDateLabel(raw['createdAt']),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              if (ticket['status'] != 'CERRADO') ...[
                if (ticket['status'] == 'RESUELTO')
                  const Text(
                    'Puedes reabrirlo respondiendo dentro de los 7 días posteriores a su resolución. El servidor confirma si el plazo sigue vigente.',
                  ),
                TextField(
                  controller: _message,
                  enabled: !_sending,
                  minLines: 2,
                  maxLines: 6,
                  maxLength: 1000,
                  decoration: const InputDecoration(labelText: 'Tu respuesta'),
                ),
                if (_uncertain)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: false,
                    title: const Text(
                      'Revisé la conversación y el mensaje no aparece',
                    ),
                    onChanged: (_) => setState(() {
                      _uncertain = false;
                      _error = null;
                    }),
                  ),
                FilledButton.icon(
                  onPressed: _sending || _loading || _uncertain ? null : _reply,
                  icon: const Icon(Icons.send_outlined),
                  label: Text(_sending ? 'Enviando…' : 'Enviar respuesta'),
                ),
              ] else ...[
                const Text(
                  'Este reporte está cerrado y ya no acepta respuestas.',
                ),
                if (widget.role != null)
                  OutlinedButton.icon(
                    onPressed: _newReport,
                    icon: const Icon(Icons.add),
                    label: const Text('Crear otro reporte'),
                  ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _SupportResponseHint extends StatelessWidget {
  const _SupportResponseHint();
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Semantics(
      liveRegion: true,
      child: Row(
        children: [
          Icon(
            Icons.mark_chat_unread_outlined,
            size: 20,
            color: Theme.of(context).colorScheme.onSecondaryContainer,
          ),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'Tienes una respuesta',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    ),
  );
}

class _ErrorMessage extends StatelessWidget {
  const _ErrorMessage({required this.text, required this.onRetry});
  final String text;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          text,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
        TextButton.icon(
          onPressed: onRetry,
          icon: const Icon(Icons.refresh),
          label: const Text('Actualizar'),
        ),
      ],
    ),
  );
}
