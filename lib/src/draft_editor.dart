import 'package:flutter/material.dart';

import 'drafts.dart';

class DraftEditor extends StatefulWidget {
  const DraftEditor({super.key, required this.store, this.draft});

  final DraftStore store;
  final Draft? draft;

  @override
  State<DraftEditor> createState() => _DraftEditorState();
}

class _DraftEditorState extends State<DraftEditor> {
  static const _buildings = {
    'Block A': ['A101', 'A102'],
    'Block B': ['B201'],
    'DK': ['DK X'],
    'Sports Facilities': ['Gym 1'],
  };
  static const _categories = [
    'Air Conditioner',
    'Projector',
    'Broken Chair',
    'Water Leakage',
    'Damaged Table',
    'Sports Equipment',
  ];

  late String _building = widget.draft?.building ?? '';
  late String _room = widget.draft?.room ?? '';
  late String _category = widget.draft?.category ?? '';
  late final _description = TextEditingController(
    text: widget.draft?.description,
  );
  bool _saving = false;
  bool _saved = false;

  bool get _dirty =>
      !_saved &&
      (_building != (widget.draft?.building ?? '') ||
          _room != (widget.draft?.room ?? '') ||
          _category != (widget.draft?.category ?? '') ||
          _description.text != (widget.draft?.description ?? ''));

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await widget.store.save(
        Draft(
          id: widget.draft?.id,
          building: _building,
          room: _room,
          category: _category,
          description: _description.text.trim(),
        ),
      );
      if (!mounted) return;
      _saved = true;
      Navigator.pop(context, true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Could not save this draft. Draft storage requires Android.',
          ),
        ),
      );
    }
  }

  Future<void> _confirmDiscard() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard unsaved changes?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Keep editing'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (mounted && discard == true) Navigator.pop(context);
  }

  Widget _picker(
    String label,
    String value,
    Iterable<String> options,
    ValueChanged<String> update,
  ) {
    return InputDecorator(
      decoration: InputDecoration(labelText: label),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          isExpanded: true,
          value: options.contains(value) ? value : null,
          hint: Text('Select $label'),
          items: [
            for (final option in options)
              DropdownMenuItem(value: option, child: Text(option)),
          ],
          onChanged: _saving || options.isEmpty
              ? null
              : (selected) {
                  if (selected != null) setState(() => update(selected));
                },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_dirty && !_saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) _confirmDiscard();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.draft == null ? 'Add report' : 'Edit draft'),
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'Save an incomplete report on this device. Cloud submission requires Supabase.',
              ),
              const SizedBox(height: 16),
              _picker('Building', _building, _buildings.keys, (value) {
                _building = value;
                _room = '';
              }),
              const SizedBox(height: 12),
              _picker(
                'Room',
                _room,
                _buildings[_building] ?? [],
                (value) => _room = value,
              ),
              const SizedBox(height: 12),
              _picker(
                'Category',
                _category,
                _categories,
                (value) => _category = value,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _description,
                decoration: const InputDecoration(labelText: 'Description'),
                enabled: !_saving,
                minLines: 3,
                maxLines: 5,
                maxLength: 500,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(_saving ? 'Saving…' : 'Save draft'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
