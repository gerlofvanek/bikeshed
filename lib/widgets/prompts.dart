import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme.dart';

void toast(
  BuildContext context,
  String message, {
  Color? color,
  Duration duration = const Duration(milliseconds: 4000),
}) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(message), backgroundColor: color, duration: duration),
  );
}

void copyText(BuildContext context, String text, String what) {
  Clipboard.setData(ClipboardData(text: text));
  toast(context, '$what copied');
}

void toastResult(BuildContext context, bool ok, String message) =>
    toast(context, message, color: ok ? AppColors.success : AppColors.danger);

Future<bool> confirm(
  BuildContext context, {
  required String title,
  String? message,
  Widget? content,
  required String action,
  Color? actionColor,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title, style: const TextStyle(color: AppColors.text)),
      content: content ??
          Text(message!, style: const TextStyle(color: AppColors.textMuted)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(action, style: TextStyle(color: actionColor)),
        ),
      ],
    ),
  );
  return result == true;
}
