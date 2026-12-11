import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Pede um texto curto num dialogo; o proprio dialogo cuida do controller
/// (descartar fora dele quebra a animacao de saida).
Future<String?> showTextPromptDialog(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  String initialText = '',
  String? labelText,
  String? hintText,
  int? maxLength,
  bool digitsOnly = false,
  Key? fieldKey,
  Key? confirmKey,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _TextPromptDialog(
      title: title,
      confirmLabel: confirmLabel,
      initialText: initialText,
      labelText: labelText,
      hintText: hintText,
      maxLength: maxLength,
      digitsOnly: digitsOnly,
      fieldKey: fieldKey,
      confirmKey: confirmKey,
    ),
  );
}

class _TextPromptDialog extends StatefulWidget {
  const _TextPromptDialog({
    required this.title,
    required this.confirmLabel,
    required this.initialText,
    required this.digitsOnly,
    this.labelText,
    this.hintText,
    this.maxLength,
    this.fieldKey,
    this.confirmKey,
  });

  final String title;
  final String confirmLabel;
  final String initialText;
  final String? labelText;
  final String? hintText;
  final int? maxLength;
  final bool digitsOnly;
  final Key? fieldKey;
  final Key? confirmKey;

  @override
  State<_TextPromptDialog> createState() => _TextPromptDialogState();
}

class _TextPromptDialogState extends State<_TextPromptDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialText,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        key: widget.fieldKey,
        controller: _controller,
        autofocus: true,
        maxLength: widget.maxLength,
        keyboardType: widget.digitsOnly ? TextInputType.number : null,
        inputFormatters: widget.digitsOnly
            ? [FilteringTextInputFormatter.digitsOnly]
            : null,
        decoration: InputDecoration(
          labelText: widget.labelText,
          hintText: widget.hintText,
        ),
        onSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: widget.confirmKey,
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}
