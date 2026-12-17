import 'package:material_ui/material_ui.dart';

import '../core/api_client.dart';

/// Alanı yazmak yerine başka yolla dolduran düğme (ör. karekod okutma).
typedef PromptScanner = ({
  IconData icon,
  String tooltip,
  Future<String?> Function(BuildContext context) run,
});

/// Tek alanlı bir diyalog açar, girilen metinle [onSubmit]'i çağırır.
/// İstek sürerken düğme döner; hata olursa mesaj diyalogda gösterilir.
/// [scan] verilirse alanın sonunda bir düğme çıkar; okunan değerle hemen gönderilir.
/// Başarılı olursa [onSubmit]'in sonucunu döndürür, vazgeçilirse `null`.
Future<T?> showTextPrompt<T>(
  BuildContext context, {
  required String title,
  required String label,
  required String action,
  required Future<T> Function(String value) onSubmit,
  String? hint,
  String? helper,
  PromptScanner? scan,
  TextCapitalization capitalization = TextCapitalization.sentences,
}) {
  return showDialog<T>(
    context: context,
    builder: (_) => _TextPromptDialog<T>(
      title: title,
      label: label,
      action: action,
      hint: hint,
      helper: helper,
      scan: scan,
      capitalization: capitalization,
      onSubmit: onSubmit,
    ),
  );
}

class _TextPromptDialog<T> extends StatefulWidget {
  const _TextPromptDialog({
    required this.title,
    required this.label,
    required this.action,
    required this.onSubmit,
    required this.capitalization,
    this.hint,
    this.helper,
    this.scan,
  });

  final String title;
  final String label;
  final String action;
  final String? hint;
  final String? helper;
  final PromptScanner? scan;
  final TextCapitalization capitalization;
  final Future<T> Function(String value) onSubmit;

  @override
  State<_TextPromptDialog<T>> createState() => _TextPromptDialogState<T>();
}

class _TextPromptDialogState<T> extends State<_TextPromptDialog<T>> {
  final _controller = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final value = _controller.text.trim();
    if (value.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.onSubmit(value);
      if (mounted) Navigator.of(context).pop(result);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.message;
        });
      }
    }
  }

  Future<void> _scan() async {
    final value = await widget.scan!.run(context);
    if (value == null || !mounted) return;
    _controller.text = value;
    await _submit();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        enabled: !_busy,
        textCapitalization: widget.capitalization,
        decoration: InputDecoration(
          labelText: widget.label,
          hintText: widget.hint,
          helperText: widget.helper,
          helperMaxLines: 3,
          suffixIcon: widget.scan == null
              ? null
              : IconButton(
                  tooltip: widget.scan!.tooltip,
                  icon: Icon(widget.scan!.icon),
                  onPressed: _busy ? null : _scan,
                ),
          errorText: _error,
          border: const OutlineInputBorder(),
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(widget.action),
        ),
      ],
    );
  }
}
