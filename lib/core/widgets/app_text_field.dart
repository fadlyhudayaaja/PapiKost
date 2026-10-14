import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';

/// Reusable form field.
/// When [obscureText] is true and no [suffixIcon] is provided,
/// a built-in visibility toggle is rendered automatically.
class AppTextField extends StatefulWidget {
  const AppTextField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.prefixIcon,
    this.suffixIcon,
    this.obscureText = false,
    this.keyboardType = TextInputType.text,
    this.validator,
    this.maxLines = 1,
    this.maxLength,
    this.inputFormatters,
    this.textInputAction,
    this.onChanged,
    this.readOnly = false,
    this.onTap,
    this.autofocus = false,
    this.fillColor,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final IconData? prefixIcon;

  /// Supply a custom suffix widget. If null and [obscureText] is true,
  /// a visibility-toggle icon is added automatically.
  final Widget? suffixIcon;

  final bool obscureText;
  final TextInputType keyboardType;
  final String? Function(String?)? validator;
  final int? maxLines;
  final int? maxLength;
  final List<TextInputFormatter>? inputFormatters;
  final TextInputAction? textInputAction;
  final void Function(String)? onChanged;
  final bool readOnly;
  final VoidCallback? onTap;
  final bool autofocus;
  final Color? fillColor;

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  late bool _hidden;

  @override
  void initState() {
    super.initState();
    _hidden = widget.obscureText;
  }

  @override
  Widget build(BuildContext context) {
    // Show built-in toggle only when field is a password field and no custom
    // suffixIcon has been provided by the caller.
    final builtInToggle = widget.obscureText && widget.suffixIcon == null;
    final effectiveSuffix = builtInToggle
        ? IconButton(
            icon: Icon(
              _hidden
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              color: AppColors.grey400,
              size: 20,
            ),
            onPressed: () => setState(() => _hidden = !_hidden),
            tooltip: _hidden ? 'Tampilkan password' : 'Sembunyikan password',
          )
        : widget.suffixIcon;

    return TextFormField(
      controller: widget.controller,
      obscureText: builtInToggle ? _hidden : widget.obscureText,
      keyboardType: widget.keyboardType,
      validator: widget.validator,
      maxLines: widget.obscureText ? 1 : widget.maxLines,
      maxLength: widget.maxLength,
      inputFormatters: widget.inputFormatters,
      textInputAction: widget.textInputAction,
      onChanged: widget.onChanged,
      readOnly: widget.readOnly,
      onTap: widget.onTap,
      autofocus: widget.autofocus,
      style: AppTextStyles.bodyMedium,
      decoration: InputDecoration(
        labelText: widget.label,
        hintText: widget.hint,
        fillColor: widget.fillColor,
        prefixIcon: widget.prefixIcon != null ? Icon(widget.prefixIcon) : null,
        suffixIcon: effectiveSuffix,
        counterText: '',
      ),
    );
  }
}
