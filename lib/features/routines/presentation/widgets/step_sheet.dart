import 'package:daylight/core/utilities/validation.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../application/routine_editor_draft.dart';

int _seq = 0;

/// Opens the add/edit step sheet. Returns the edited step, or null when
/// dismissed. [existing] null = new step.
Future<EditableStep?> showStepSheet(BuildContext context, {EditableStep? existing}) {
  return showGlassSheet<EditableStep>(
    context,
    title: existing == null ? 'New step' : 'Edit step',
    builder: (_) => _StepForm(existing: existing),
  );
}

class _StepForm extends StatefulWidget {
  const _StepForm({this.existing});

  final EditableStep? existing;

  @override
  State<_StepForm> createState() => _StepFormState();
}

class _StepFormState extends State<_StepForm> {
  late final TextEditingController _title = TextEditingController(text: widget.existing?.title ?? '');
  late final TextEditingController _description = TextEditingController(text: widget.existing?.description ?? '');
  late final TextEditingController _duration =
      TextEditingController(text: widget.existing?.durationMinutes?.toString() ?? '');
  String? _titleError;
  String? _durationError;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _duration.dispose();
    super.dispose();
  }

  void _submit() {
    final titleError = validateStepTitle(_title.text);
    final (minutes, durationError) = parseStepDuration(_duration.text);
    final descriptionTooLong = _description.text.trim().runes.length > TextLimits.description;
    setState(() {
      _titleError = titleError;
      _durationError = durationError;
    });
    if (titleError != null || durationError != null || descriptionTooLong) {
      Haptics.warning();
      return;
    }
    final description = _description.text.trim();
    final existing = widget.existing;
    final result = EditableStep(
      localKey: existing?.localKey ?? 'new-${_seq++}',
      id: existing?.id,
      title: _title.text.trim(),
      description: description.isEmpty ? null : description,
      durationMinutes: minutes,
    );
    Haptics.light();
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DaylightTextField(
            key: const ValueKey('step-title-field'),
            controller: _title,
            label: 'Title',
            hint: 'e.g. Drink a glass of water',
            errorText: _titleError,
            autofocus: widget.existing == null,
            maxLength: TextLimits.stepTitle,
            textInputAction: TextInputAction.next,
            onChanged: (_) {
              if (_titleError != null) setState(() => _titleError = null);
            },
          ),
          const SizedBox(height: Space.md),
          DaylightTextField(
            key: const ValueKey('step-description-field'),
            controller: _description,
            label: 'Description (optional)',
            hint: 'A short note for this step',
            maxLines: 3,
            minLines: 1,
            maxLength: TextLimits.description,
          ),
          const SizedBox(height: Space.md),
          DaylightTextField(
            key: const ValueKey('step-duration-field'),
            controller: _duration,
            label: 'Duration in minutes (optional)',
            hint: 'Adds a timer while you run the routine',
            errorText: _durationError,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
            prefixIcon: Icons.timer_rounded,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            onChanged: (_) {
              if (_durationError != null) setState(() => _durationError = null);
            },
          ),
          const SizedBox(height: Space.xl),
          DaylightButton(
            key: const ValueKey('step-save'),
            label: widget.existing == null ? 'Add step' : 'Save step',
            icon: widget.existing == null ? Icons.add_rounded : Icons.check_rounded,
            onPressed: _submit,
          ),
          const SizedBox(height: Space.xs),
          Text(
            'Steps are saved with the routine.',
            textAlign: TextAlign.center,
            style: AppText.caption.copyWith(color: dl.textTertiary),
          ),
        ],
      ),
    );
  }
}
