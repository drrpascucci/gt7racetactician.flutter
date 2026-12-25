import 'package:flutter/material.dart';

class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.backgroundColor = const Color(0xFF333333),
    this.foregroundColor = const Color(0xFFAAAAAA),
    this.borderColor = const Color(0xFF555555),
    this.compact = false,
    this.buttonIcon,
    this.disabledForegroundColor,
  });

  final String label;
  final VoidCallback? onPressed;
  final Color backgroundColor;
  final Color foregroundColor;
  final Color borderColor;
  final bool compact;
  final IconData? buttonIcon;

  /// Label colour when disabled; the theme's when null.
  final Color? disabledForegroundColor;

  Widget getButtonChild() {
    if (buttonIcon == null) return Text(label);
    return Tooltip(message: label, child: Icon(buttonIcon!));
  }

  @override
  Widget build(BuildContext context) {
    return ElevatedButton(
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: backgroundColor,
        foregroundColor: foregroundColor,
        disabledForegroundColor: disabledForegroundColor,
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 8 : 12,
          vertical: compact ? 4 : 8,
        ),
        minimumSize: Size(0, compact ? 32 : 40),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(4),
          side: BorderSide(color: borderColor),
        ),
        textStyle: TextStyle(
          fontSize: compact ? 11 : 13,
          fontWeight: FontWeight.bold,
        ),
      ),
      child: getButtonChild(),
    );
  }
}
