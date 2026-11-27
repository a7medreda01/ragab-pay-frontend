import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/i18n/i18n_service.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../data/models/listing_models.dart';

/// Matches `src/app/listings/listing-wizard.ts` & `.html` and edit form in `listing-management.html`:
/// - Step-by-step creation wizard (6 fields + review step) OR single-form edit mode for Draft/Paused listings
/// - Exact validation rules:
///   `name` 5..160, `location` 2..100, `category` in [apartment, chalet, villa, corporate],
///   `nightlyRate` 1..1,000,000, `guests` 1..100, `description` 20..2000
Future<ListingDraft?> showListingWizardSheet(
  BuildContext context, {
  ManagedListing? existing,
}) {
  return showModalBottomSheet<ListingDraft>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(borderRadius: AppRadius.sheetTopRadius),
    builder: (_) => _ListingWizardSheet(existing: existing),
  );
}

class _ListingWizardSheet extends ConsumerStatefulWidget {
  const _ListingWizardSheet({this.existing});

  final ManagedListing? existing;

  @override
  ConsumerState<_ListingWizardSheet> createState() => _ListingWizardSheetState();
}

class _ListingWizardSheetState extends ConsumerState<_ListingWizardSheet> {
  static const List<String> _categories = [
    'apartment',
    'chalet',
    'villa',
    'corporate',
  ];

  final _nameCtrl = TextEditingController();
  final _locationCtrl = TextEditingController();
  final _rateCtrl = TextEditingController();
  final _guestsCtrl = TextEditingController();
  final _descCtrl = TextEditingController();

  String _category = 'apartment';
  int _step = 0; // 0..5 = fields, 6 = review (for new listing wizard)
  String _validationError = '';

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _nameCtrl.text = e.name;
      _locationCtrl.text = e.location;
      _category = _categories.contains(e.category) ? e.category : 'apartment';
      _rateCtrl.text = e.nightlyRate.toStringAsFixed(0);
      _guestsCtrl.text = e.guests.toString();
      _descCtrl.text = e.description;
    } else {
      _guestsCtrl.text = '2';
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _locationCtrl.dispose();
    _rateCtrl.dispose();
    _guestsCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  bool _validateStep(int index) {
    switch (index) {
      case 0:
        final n = _nameCtrl.text.trim();
        return n.length >= 5 && n.length <= 160;
      case 1:
        final l = _locationCtrl.text.trim();
        return l.length >= 2 && l.length <= 100;
      case 2:
        return _categories.contains(_category);
      case 3:
        final rate = double.tryParse(_rateCtrl.text.trim());
        return rate != null && rate >= 1 && rate <= 1000000;
      case 4:
        final g = int.tryParse(_guestsCtrl.text.trim());
        return g != null && g >= 1 && g <= 100;
      case 5:
        final d = _descCtrl.text.trim();
        return d.length >= 20 && d.length <= 2000;
      default:
        return true;
    }
  }

  bool _validateAll() {
    for (var i = 0; i < 6; i++) {
      if (!_validateStep(i)) return false;
    }
    return true;
  }

  ListingDraft _buildDraft() {
    return ListingDraft(
      name: _nameCtrl.text.trim(),
      location: _locationCtrl.text.trim(),
      category: _category,
      description: _descCtrl.text.trim(),
      nightlyRate: double.parse(_rateCtrl.text.trim()),
      guests: int.parse(_guestsCtrl.text.trim()),
    );
  }

  void _continueWizard(I18nState i18n) {
    if (_step < 6) {
      if (!_validateStep(_step)) {
        setState(() => _validationError = i18n.text('wizard.invalid'));
        return;
      }
      setState(() {
        _validationError = '';
        _step++;
      });
      return;
    }

    if (!_validateAll()) {
      setState(() => _validationError = i18n.text('wizard.invalid'));
      return;
    }
    Navigator.of(context).pop(_buildDraft());
  }

  void _saveEdit(I18nState i18n) {
    if (!_validateAll()) {
      setState(() => _validationError = i18n.text('wizard.invalid'));
      return;
    }
    Navigator.of(context).pop(_buildDraft());
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);

    return Directionality(
      textDirection: i18n.direction,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            12,
            18,
            MediaQuery.of(context).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: AppColors.line,
                      borderRadius: AppRadius.pillRadius,
                    ),
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _isEditing
                            ? i18n.text('host.edit')
                            : i18n.text('host.add'),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const AppIcon(AppIconName.close, size: 20),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (_isEditing) _buildEditForm(i18n) else _buildStepWizard(i18n),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStepWizard(I18nState i18n) {
    final labels = [
      'host.name',
      'host.location',
      'host.category',
      'host.rate',
      'host.guests',
      'host.description',
    ];
    final isReview = _step == 6;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          i18n.text('wizard.progress', {'current': _step + 1, 'total': 7}),
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: AppColors.blue,
          ),
        ),
        const SizedBox(height: 4),
        LinearProgressIndicator(
          value: (_step + 1) / 7,
          backgroundColor: AppColors.surfaceSubtle,
          color: AppColors.blue,
          borderRadius: AppRadius.pillRadius,
        ),
        const SizedBox(height: 14),
        Text(
          i18n.text(isReview ? 'wizard.review' : labels[_step]),
          style: const TextStyle(
            fontSize: 16.5,
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 12),

        if (_step == 0)
          TextField(
            controller: _nameCtrl,
            maxLength: 160,
            autofocus: true,
            decoration: InputDecoration(
              labelText: i18n.text('host.name'),
              helperText: '5 – 160',
            ),
          )
        else if (_step == 1)
          TextField(
            controller: _locationCtrl,
            maxLength: 100,
            autofocus: true,
            decoration: InputDecoration(
              labelText: i18n.text('host.location'),
              helperText: '2 – 100',
            ),
          )
        else if (_step == 2)
          DropdownButtonFormField<String>(
            initialValue: _category,
            decoration: InputDecoration(labelText: i18n.text('host.category')),
            items: _categories
                .map(
                  (c) => DropdownMenuItem(
                    value: c,
                    child: Text(i18n.text('category.$c')),
                  ),
                )
                .toList(),
            onChanged: (v) {
              if (v != null) setState(() => _category = v);
            },
          )
        else if (_step == 3)
          TextField(
            controller: _rateCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textDirection: TextDirection.ltr,
            autofocus: true,
            decoration: InputDecoration(
              labelText: i18n.text('host.rate'),
              helperText: '1 – 1,000,000 EGP',
            ),
          )
        else if (_step == 4)
          TextField(
            controller: _guestsCtrl,
            keyboardType: TextInputType.number,
            textDirection: TextDirection.ltr,
            autofocus: true,
            decoration: InputDecoration(
              labelText: i18n.text('host.guests'),
              helperText: '1 – 100',
            ),
          )
        else if (_step == 5)
          TextField(
            controller: _descCtrl,
            maxLines: 5,
            maxLength: 2000,
            autofocus: true,
            decoration: InputDecoration(
              labelText: i18n.text('host.description'),
              helperText: '20 – 2000',
              alignLabelWithHint: true,
            ),
          )
        else ...[
          _ReviewRow(label: i18n.text('host.name'), value: _nameCtrl.text.trim()),
          _ReviewRow(label: i18n.text('host.location'), value: _locationCtrl.text.trim()),
          _ReviewRow(
            label: i18n.text('host.category'),
            value: i18n.text('category.$_category'),
          ),
          _ReviewRow(label: i18n.text('host.rate'), value: '${_rateCtrl.text.trim()} EGP'),
          _ReviewRow(label: i18n.text('host.guests'), value: _guestsCtrl.text.trim()),
          _ReviewRow(
            label: i18n.text('host.description'),
            value: _descCtrl.text.trim(),
          ),
          const SizedBox(height: 8),
          Text(
            i18n.text('wizard.draftHelp'),
            style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
          ),
        ],

        if (_validationError.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            _validationError,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.errorText,
            ),
          ),
        ],

        const SizedBox(height: 16),
        Row(
          children: [
            if (_step > 0) ...[
              OutlinedButton(
                onPressed: () => setState(() {
                  _validationError = '';
                  _step--;
                }),
                child: Text(i18n.text('wizard.back')),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: ElevatedButton(
                onPressed: () => _continueWizard(i18n),
                child: Text(
                  i18n.text(isReview ? 'wizard.saveDraft' : 'wizard.next'),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildEditForm(I18nState i18n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _nameCtrl,
          maxLength: 160,
          decoration: InputDecoration(labelText: i18n.text('host.name')),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _locationCtrl,
          maxLength: 100,
          decoration: InputDecoration(labelText: i18n.text('host.location')),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          initialValue: _category,
          decoration: InputDecoration(labelText: i18n.text('host.category')),
          items: _categories
              .map(
                (c) => DropdownMenuItem(
                  value: c,
                  child: Text(i18n.text('category.$c')),
                ),
              )
              .toList(),
          onChanged: (v) {
            if (v != null) setState(() => _category = v);
          },
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _rateCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(labelText: i18n.text('host.rate')),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _guestsCtrl,
                keyboardType: TextInputType.number,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(labelText: i18n.text('host.guests')),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _descCtrl,
          maxLines: 4,
          maxLength: 2000,
          decoration: InputDecoration(
            labelText: i18n.text('host.description'),
            alignLabelWithHint: true,
          ),
        ),
        if (_validationError.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            _validationError,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.errorText,
            ),
          ),
        ],
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(i18n.text('host.cancel')),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ElevatedButton(
                onPressed: () => _saveEdit(i18n),
                child: Text(i18n.text('host.save')),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ReviewRow extends StatelessWidget {
  const _ReviewRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(fontSize: 14, color: AppColors.ink),
          ),
        ],
      ),
    );
  }
}
