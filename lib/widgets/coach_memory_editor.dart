import 'package:flutter/material.dart';

import '../agent/coach_memory.dart';

class CoachMemoryEditor extends StatefulWidget {
  final CoachMemory memory;
  final Future<void> Function(CoachMemory) save;
  const CoachMemoryEditor({
    super.key,
    required this.memory,
    required this.save,
  });

  @override
  State<CoachMemoryEditor> createState() => _CoachMemoryEditorState();
}

class _CoachMemoryEditorState extends State<CoachMemoryEditor> {
  late final fields = {
    for (final f in MemoryField.values)
      f: TextEditingController(text: widget.memory.value(f)),
  };
  bool saving = false;
  String? error;

  @override
  void dispose() {
    for (final field in fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (saving) return;
    setState(() => saving = true);
    try {
      var memory = widget.memory;
      final now = DateTime.now();
      for (final e in fields.entries) {
        memory = memory.edit(e.key, e.value.text, now);
      }
      await widget.save(memory);
      if (mounted) Navigator.pop(context, memory);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        saving = false;
        error = e is ArgumentError
            ? 'Please shorten the entry.'
            : 'Could not save on this device. Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final expires = widget.memory.expires?.toLocal();
    return PopScope(
      canPop: !saving,
      child: Scaffold(
        appBar: AppBar(title: const Text('Coach memory')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'Saved in secure storage on this device, outside app exports. Choose whether to share these fields with OpenRouter in each chat. Avoid secrets.',
              ),
              const SizedBox(height: 16),
              for (final e in fields.entries)
                TextField(
                  enabled: !saving,
                  controller: e.value,
                  maxLength: e.key.limit,
                  minLines: 1,
                  maxLines: 3,
                  decoration: InputDecoration(
                    labelText: e.key.label,
                    alignLabelWithHint: true,
                  ),
                ),
              if (expires != null)
                Text(
                  'Saved priority ${DateTime.now().isBefore(expires) ? "expires" : "expired"} on ${MaterialLocalizations.of(context).formatMediumDate(expires)}. Edit to update.',
                ),
              const Text(
                'Clear a field and save to forget it. Previous chat messages and data already sent are unaffected.',
              ),
              TextButton(
                onPressed: saving
                    ? null
                    : () {
                        for (final c in fields.values) {
                          c.clear();
                        }
                      },
                child: const Text('Clear all fields'),
              ),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              FilledButton(
                onPressed: saving ? null : save,
                child: const Text('Save on device'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
