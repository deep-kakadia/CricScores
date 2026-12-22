import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import '../utils/join_key.dart';

/// Entry field for a match join key, laid out as `XXXX - XXXX`.
///
/// The dash and the spaces around it are drawn by this widget and sit between
/// two separate input groups. They are never part of the editable text, so the
/// user types only the eight characters and can never delete, duplicate or
/// move the separator.
///
/// Typing flows left to right across the groups and backspace flows back, so
/// it behaves like one field split in two rather than two fields.
class JoinKeyField extends StatefulWidget {
  const JoinKeyField({
    super.key,
    required this.onChanged,
    this.onCompleted,
    this.enabled = true,
    this.autofocus = false,
    this.errorText,
  });

  /// Fires on every edit with the current normalised value (0-8 characters).
  final ValueChanged<String> onChanged;

  /// Fires once all eight characters are present and valid.
  final ValueChanged<String>? onCompleted;

  final bool enabled;
  final bool autofocus;
  final String? errorText;

  @override
  State<JoinKeyField> createState() => _JoinKeyFieldState();
}

class _JoinKeyFieldState extends State<JoinKeyField> {
  final _firstController = TextEditingController();
  final _secondController = TextEditingController();
  final _firstFocus = FocusNode();
  final _secondFocus = FocusNode();

  static const int _groupLength = 4;

  @override
  void dispose() {
    _firstController.dispose();
    _secondController.dispose();
    _firstFocus.dispose();
    _secondFocus.dispose();
    super.dispose();
  }

  String get _value => _firstController.text + _secondController.text;

  void _emit() {
    final value = _value;
    widget.onChanged(value);
    if (value.length == JoinKey.length && JoinKey.isValid(value)) {
      widget.onCompleted?.call(value);
    }
  }

  void _onFirstChanged(String raw) {
    // A paste of the whole key lands in the first group; split it across both
    // rather than truncating what the user pasted.
    if (raw.length > _groupLength) {
      final normalised = JoinKey.normalise(raw);
      _firstController.value = TextEditingValue(
        text: normalised.substring(0, _groupLength),
        selection: const TextSelection.collapsed(offset: _groupLength),
      );
      final rest = normalised.length > _groupLength
          ? normalised.substring(
              _groupLength,
              normalised.length.clamp(0, JoinKey.length),
            )
          : '';
      _secondController.value = TextEditingValue(
        text: rest,
        selection: TextSelection.collapsed(offset: rest.length),
      );
      _secondFocus.requestFocus();
      _emit();
      return;
    }

    if (raw.length == _groupLength) {
      // Advance automatically, the way an OTP field does.
      _secondFocus.requestFocus();
    }
    _emit();
  }

  void _onSecondChanged(String raw) {
    if (raw.isEmpty) {
      // Backspace past the start of the second group steps back into the
      // first, so the whole key is editable without touching the screen.
      _firstFocus.requestFocus();
      _firstController.selection = TextSelection.collapsed(
        offset: _firstController.text.length,
      );
    }
    _emit();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hasError = widget.errorText != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: _group(
                controller: _firstController,
                focusNode: _firstFocus,
                onChanged: _onFirstChanged,
                autofocus: widget.autofocus,
                textInputAction: TextInputAction.next,
                hasError: hasError,
                isDark: isDark,
              ),
            ),
            // The fixed separator. Always visible, including before anything
            // is typed, and not part of any editable field.
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                '-',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: isDark
                      ? AppColors.textSecondaryDark
                      : AppColors.textSecondaryLight,
                ),
              ),
            ),
            Flexible(
              child: _group(
                controller: _secondController,
                focusNode: _secondFocus,
                onChanged: _onSecondChanged,
                autofocus: false,
                textInputAction: TextInputAction.done,
                hasError: hasError,
                isDark: isDark,
              ),
            ),
          ],
        ),
        if (hasError)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(
              children: [
                const Icon(Icons.error_outline_rounded,
                    size: 16, color: AppColors.wicket),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    widget.errorText!,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: AppColors.wicket),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _group({
    required TextEditingController controller,
    required FocusNode focusNode,
    required ValueChanged<String> onChanged,
    required bool autofocus,
    required TextInputAction textInputAction,
    required bool hasError,
    required bool isDark,
  }) {
    return TextField(
      controller: controller,
      focusNode: focusNode,
      enabled: widget.enabled,
      autofocus: autofocus,
      textAlign: TextAlign.center,
      textInputAction: textInputAction,
      autocorrect: false,
      enableSuggestions: false,
      textCapitalization: TextCapitalization.characters,
      keyboardType: TextInputType.visiblePassword, // letters + digits, no emoji
      maxLength: _groupLength,
      style: const TextStyle(
        fontSize: 26,
        fontWeight: FontWeight.w700,
        letterSpacing: 8,
        fontFeatures: [FontFeature.tabularFigures()],
      ),
      inputFormatters: [
        // Only characters that can appear in a key, upper-cased as typed.
        FilteringTextInputFormatter.allow(RegExp('[a-zA-Z0-9]')),
        TextInputFormatter.withFunction((oldValue, newValue) {
          return newValue.copyWith(text: newValue.text.toUpperCase());
        }),
      ],
      decoration: InputDecoration(
        counterText: '', // maxLength would otherwise print "0/4"
        hintText: '••••',
        hintStyle: TextStyle(
          letterSpacing: 8,
          color: isDark
              ? AppColors.textTertiaryDark
              : AppColors.textTertiaryLight,
        ),
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: hasError ? AppColors.wicket : AppColors.dividerDark,
            width: 1.4,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: hasError ? AppColors.wicket : AppColors.primary,
            width: 2,
          ),
        ),
      ),
      onChanged: onChanged,
    );
  }
}
