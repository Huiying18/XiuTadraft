import 'dart:math';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'accounts/account_widgets.dart';
import 'accounts/account_service.dart';
import 'drafts.dart';
import 'app_colors.dart';

enum DraftEditorResult { saved, submitted, submittedOffline }

class DraftEditor extends StatefulWidget {
  const DraftEditor({
    super.key,
    required this.store,
    this.service,
    this.draft,
    this.bottomNavigationBar,
  });

  final DraftStore store;
  final AccountService? service;
  final Draft? draft;
  final Widget? bottomNavigationBar;

  @override
  State<DraftEditor> createState() => _DraftEditorState();
}

class _DraftEditorState extends State<DraftEditor> {
  late String _building = widget.draft?.building ?? '';
  late String _room = widget.draft?.room ?? '';
  late String _category = widget.draft?.category ?? '';
  late final _description = TextEditingController(
    text: widget.draft?.description,
  );
  bool _saving = false;
  bool _saved = false;
  bool _loadingOptions = true;
  String? _optionsError;
  List<Map<String, dynamic>> _locations = [];
  List<Map<String, dynamic>> _rooms = [];
  List<Map<String, dynamic>> _categories = [];

  @override
  void initState() {
    super.initState();
    _loadOptions();
  }

  Future<void> _loadOptions() async {
    final service = widget.service;
    if (service == null) {
      final cached = await _loadCachedOptions();
      if (!cached && mounted) {
        setState(() {
          _loadingOptions = false;
          _optionsError = 'Report options require a Supabase connection.';
        });
      }
      return;
    }
    setState(() {
      _loadingOptions = true;
      _optionsError = null;
    });
    try {
      final values = await Future.wait([
        service.client
            .from('facility_locations')
            .select('id,name')
            .eq('is_active', true)
            .order('name'),
        service.client
            .from('facility_rooms')
            .select('id,name,location_id')
            .eq('is_active', true)
            .order('name'),
        service.client
            .from('facility_categories')
            .select('id,name')
            .eq('is_active', true)
            .order('name'),
      ]);
      if (!mounted) return;
      try {
        await widget.store.cacheJson('facility_options', {
          'locations': values[0],
          'rooms': values[1],
          'categories': values[2],
        });
      } catch (_) {
        // Keep online report creation available when SQLite cannot be reached.
      }
      setState(() {
        _locations = List<Map<String, dynamic>>.from(values[0]);
        _rooms = List<Map<String, dynamic>>.from(values[1]);
        _categories = List<Map<String, dynamic>>.from(values[2]);
        _loadingOptions = false;
      });
    } catch (_) {
      if (!mounted) return;
      final cached = await _loadCachedOptions();
      if (!cached && mounted) {
        setState(() {
          _loadingOptions = false;
          _optionsError = 'Could not load venues, classes, and categories.';
        });
      }
    }
  }

  Future<bool> _loadCachedOptions() async {
    try {
      final cached = await widget.store.readCachedJson('facility_options');
      if (cached is! Map || !mounted) return false;
      final locations = cached['locations'];
      final rooms = cached['rooms'];
      final categories = cached['categories'];
      if (locations is! List || rooms is! List || categories is! List) {
        return false;
      }
      setState(() {
        _locations = locations
            .whereType<Map>()
            .map((row) => Map<String, dynamic>.from(row))
            .toList();
        _rooms = rooms
            .whereType<Map>()
            .map((row) => Map<String, dynamic>.from(row))
            .toList();
        _categories = categories
            .whereType<Map>()
            .map((row) => Map<String, dynamic>.from(row))
            .toList();
        _loadingOptions = false;
        _optionsError = null;
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  String? get _selectedLocationId => _locations
      .where((row) => row['name'] == _building)
      .map((row) => row['id'] as String)
      .firstOrNull;

  String? get _selectedRoomId => _rooms
      .where(
        (row) =>
            row['name'] == _room && row['location_id'] == _selectedLocationId,
      )
      .map((row) => row['id'] as String)
      .firstOrNull;

  String? get _selectedCategoryId => _categories
      .where((row) => row['name'] == _category)
      .map((row) => row['id'] as String)
      .firstOrNull;

  List<String> get _venueNames =>
      _locations.map((row) => row['name'] as String).toList();
  List<String> get _roomNames => _rooms
      .where((row) => row['location_id'] == _selectedLocationId)
      .map((row) => row['name'] as String)
      .toList();
  List<String> get _categoryNames =>
      _categories.map((row) => row['name'] as String).toList();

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

  bool _validate() {
    if (_building.isEmpty ||
        _room.isEmpty ||
        _category.isEmpty ||
        _description.text.trim().length < 10) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Choose a venue, class, category, and enter at least 10 characters.',
          ),
        ),
      );
      return false;
    }
    return true;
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
      Navigator.pop(context, DraftEditorResult.saved);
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

  String _newRequestId() {
    final bytes = List<int>.generate(16, (_) => Random.secure().nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes
        .map((value) => value.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  Future<void> _submit() async {
    if (!_validate()) return;
    final service = widget.service;
    final locationId = _selectedLocationId;
    final roomId = _selectedRoomId;
    final categoryId = _selectedCategoryId;
    if (service == null ||
        locationId == null ||
        roomId == null ||
        categoryId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Select valid venue, class, and category options.'),
        ),
      );
      return;
    }
    setState(() => _saving = true);
    final report = OfflineReport(
      requestId: _newRequestId(),
      locationId: locationId,
      roomId: roomId,
      categoryId: categoryId,
      locationName: _building,
      roomName: _room,
      categoryName: _category,
      description: _description.text.trim(),
      createdAt: DateTime.now().toUtc().toIso8601String(),
    );
    try {
      await widget.store.queueReport(report);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not save this report on the device.'),
        ),
      );
      return;
    }
    var hasNetwork = true;
    try {
      final connectivity = await Connectivity().checkConnectivity();
      hasNetwork = connectivity.any(
        (result) => result != ConnectivityResult.none,
      );
    } catch (_) {
      // Try Supabase directly if the platform connectivity check is unavailable.
    }
    if (!hasNetwork) {
      if (widget.draft?.id != null) {
        try {
          await widget.store.delete(widget.draft!.id!);
        } catch (_) {}
      }
      if (mounted) Navigator.pop(context, DraftEditorResult.submittedOffline);
      return;
    }
    try {
      await service.client.from('facility_reports').insert({
        'client_request_id': report.requestId,
        'location_id': locationId,
        'room_id': roomId,
        'category_id': categoryId,
        'description': _description.text.trim(),
        'photo_path': null,
      });
      await widget.store.removeQueuedReport(report.requestId);
      if (widget.draft?.id != null) {
        try {
          await widget.store.delete(widget.draft!.id!);
        } catch (_) {
          // A successful cloud submission takes priority over local cleanup.
        }
      }
      if (mounted) Navigator.pop(context, DraftEditorResult.submitted);
    } on PostgrestException catch (error) {
      if (error.code == '23505') {
        try {
          await widget.store.removeQueuedReport(report.requestId);
        } catch (_) {}
        if (mounted) Navigator.pop(context, DraftEditorResult.submitted);
        return;
      }
      try {
        await widget.store.removeQueuedReport(report.requestId);
      } catch (_) {}
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.message)));
    } catch (_) {
      if (!mounted) return;
      if (widget.draft?.id != null) {
        try {
          await widget.store.delete(widget.draft!.id!);
        } catch (_) {}
      }
      if (!mounted) return;
      Navigator.pop(context, DraftEditorResult.submittedOffline);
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
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: XiuTaColors.ink,
        ),
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: XiuTaColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: XiuTaColors.border),
        ),
        contentPadding: const EdgeInsets.fromLTRB(12, 9, 12, 4),
      ),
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
        backgroundColor: XiuTaColors.background,
        bottomNavigationBar: widget.bottomNavigationBar,
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 22),
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.maybePop(context),
                    icon: const Icon(Icons.arrow_back_ios_new, size: 19),
                    tooltip: 'Back',
                  ),
                  Expanded(child: const Center(child: XiuTaPageLogo())),
                  const SizedBox(width: 48),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                widget.draft == null ? 'Add New Report' : 'Edit Draft',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: XiuTaColors.ink,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                widget.draft == null
                    ? 'Tell us about the facility issue.'
                    : 'Update your report and submit when ready.',
                style: const TextStyle(
                  fontSize: 12,
                  color: XiuTaColors.secondaryInk,
                ),
              ),
              const SizedBox(height: 12),
              if (_loadingOptions)
                const Padding(
                  padding: EdgeInsets.all(18),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_optionsError != null)
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _optionsError!,
                        style: const TextStyle(color: XiuTaColors.rejected),
                      ),
                    ),
                    TextButton(
                      onPressed: _loadOptions,
                      child: const Text('Retry'),
                    ),
                  ],
                )
              else ...[
                _picker('Choose Venue *', _building, _venueNames, (value) {
                  _building = value;
                  _room = '';
                }),
                const SizedBox(height: 8),
                _picker(
                  'Choose Class *',
                  _room,
                  _roomNames,
                  (value) => _room = value,
                ),
                const SizedBox(height: 8),
                _picker(
                  'Report Category *',
                  _category,
                  _categoryNames,
                  (value) => _category = value,
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _description,
                  decoration: InputDecoration(
                    labelText: 'Description *',
                    hintText: 'Describe the facility issue...',
                    alignLabelWithHint: true,
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: XiuTaColors.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: XiuTaColors.border),
                    ),
                  ),
                  enabled: !_saving,
                  minLines: 3,
                  maxLines: 4,
                  maxLength: 200,
                  onChanged: (_) => setState(() {}),
                ),
              ],
              const SizedBox(height: 2),
              const Text(
                'Add Photo (Optional)',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: XiuTaColors.ink,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                height: 72,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: XiuTaColors.border),
                ),
                child: const Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.add_photo_alternate_outlined,
                        color: XiuTaColors.primary,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Photo upload coming soon',
                        style: TextStyle(
                          fontSize: 11,
                          color: XiuTaColors.secondaryInk,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 13),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _saving ? null : _save,
                      icon: const Icon(Icons.save_outlined, size: 16),
                      label: Text(_saving ? 'Saving…' : 'Save Draft'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: XiuTaColors.primaryStrong,
                        side: const BorderSide(color: XiuTaColors.primary),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed:
                          _saving || _loadingOptions || _optionsError != null
                          ? null
                          : _submit,
                      icon: const Icon(Icons.send_outlined, size: 16),
                      label: const Text('Submit Report'),
                      style: FilledButton.styleFrom(
                        backgroundColor: XiuTaColors.primary,
                        disabledBackgroundColor: XiuTaColors.primary.withValues(
                          alpha: .55,
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
