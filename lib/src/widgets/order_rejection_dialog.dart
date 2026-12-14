import 'package:flutter/material.dart';

class OrderRejection {
  const OrderRejection(this.code, this.text);
  final String code;
  final String? text;
}

class OrderRejectionDialog extends StatefulWidget {
  const OrderRejectionDialog({super.key});
  @override
  State<OrderRejectionDialog> createState() => _OrderRejectionDialogState();
}

class _OrderRejectionDialogState extends State<OrderRejectionDialog> {
  final _form = GlobalKey<FormState>();
  final _text = TextEditingController();
  String? _code;
  static const _reasons = {
    'SIN_STOCK': 'Sin stock',
    'LOCAL_CERRADO': 'Local cerrado',
    'ALTA_DEMANDA': 'Alta demanda',
    'FUERA_COBERTURA': 'Fuera de cobertura',
    'OTRO': 'Otro motivo',
  };
  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Rechazar pedido'),
    content: SingleChildScrollView(
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Motivo del rechazo',
              ),
              items: [
                for (final entry in _reasons.entries)
                  DropdownMenuItem(value: entry.key, child: Text(entry.value)),
              ],
              onChanged: (value) => setState(() => _code = value),
              validator: (value) =>
                  value == null ? 'Selecciona un motivo.' : null,
            ),
            TextFormField(
              controller: _text,
              maxLength: 200,
              minLines: 2,
              maxLines: 4,
              decoration: InputDecoration(
                labelText: _code == 'OTRO'
                    ? 'Explica el motivo'
                    : 'Detalle (opcional)',
              ),
              validator: (value) =>
                  _code == 'OTRO' && (value ?? '').trim().isEmpty
                  ? 'Describe el motivo del rechazo.'
                  : null,
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Volver'),
      ),
      FilledButton(
        onPressed: () {
          if (_form.currentState!.validate()) {
            Navigator.pop(
              context,
              OrderRejection(
                _code!,
                _text.text.trim().isEmpty ? null : _text.text.trim(),
              ),
            );
          }
        },
        child: const Text('Rechazar'),
      ),
    ],
  );
}
