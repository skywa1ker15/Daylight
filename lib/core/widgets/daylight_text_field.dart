import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_text.dart';
import '../../app/theme/daylight_theme.dart';
import '../../app/theme/tokens.dart';

/// Text input with an optional label above the field (Apple-style, no
/// floating label), soft glass fill and a counter that appears only when the
/// user nears [maxLength].
class DaylightTextField extends StatelessWidget {
  const DaylightTextField({
    super.key,
    this.controller,
    this.focusNode,
    this.label,
    this.hint,
    this.initialValue,
    this.errorText,
    this.helperText,
    this.maxLength,
    this.maxLines = 1,
    this.minLines,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.sentences,
    this.onChanged,
    this.onSubmitted,
    this.validator,
    this.autofocus = false,
    this.enabled = true,
    this.obscureText = false,
    this.autofillHints,
    this.prefixIcon,
    this.suffix,
    this.inputFormatters,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? label;
  final String? hint;

  /// Only used when [controller] is null.
  final String? initialValue;
  final String? errorText;
  final String? helperText;
  final int? maxLength;
  final int? maxLines;
  final int? minLines;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final FormFieldValidator<String>? validator;
  final bool autofocus;
  final bool enabled;
  final bool obscureText;
  final Iterable<String>? autofillHints;
  final IconData? prefixIcon;
  final Widget? suffix;
  final List<TextInputFormatter>? inputFormatters;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final field = TextFormField(
      controller: controller,
      initialValue: controller == null ? initialValue : null,
      focusNode: focusNode,
      maxLength: maxLength,
      maxLengthEnforcement: MaxLengthEnforcement.enforced,
      maxLines: obscureText ? 1 : maxLines,
      minLines: minLines,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      textCapitalization: textCapitalization,
      onChanged: onChanged,
      onFieldSubmitted: onSubmitted,
      validator: validator,
      autofocus: autofocus,
      enabled: enabled,
      obscureText: obscureText,
      autofillHints: autofillHints,
      inputFormatters: inputFormatters,
      style: AppText.body.copyWith(color: dl.textPrimary, fontSize: 16),
      cursorWidth: 2,
      cursorRadius: const Radius.circular(2),
      buildCounter: maxLength == null
          ? null
          : (context, {required currentLength, required isFocused, required maxLength}) {
              if (maxLength == null || currentLength < (maxLength * 0.8).floor()) return null;
              return Text(
                '$currentLength / $maxLength',
                style: AppText.caption.copyWith(
                  color: currentLength >= maxLength ? dl.warning : dl.textTertiary,
                ),
              );
            },
      decoration: InputDecoration(
        hintText: hint,
        errorText: errorText,
        helperText: helperText,
        prefixIcon: prefixIcon == null ? null : Icon(prefixIcon, size: 20),
        suffixIcon: suffix,
      ),
    );

    if (label == null) return field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: Padding(
          padding: const EdgeInsets.only(left: Space.xs, bottom: Space.sm),
          child: Text(
            label!,
            style: AppText.caption.copyWith(color: dl.textSecondary, fontWeight: FontWeight.w600),
          ),
        ),
        ),
        Semantics(label: label, child: field),
      ],
    );
  }
}
