import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'theme.dart';

/// A coloured box with an icon and text: the one way findings are shown.
class Notice extends StatelessWidget {
  const Notice({
    required this.tone,
    required this.title,
    this.lines = const <String>[],
    this.child,
    super.key,
  });

  final Tone tone;
  final String title;
  final List<String> lines;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final fg = tone.foreground(s);
    return Semantics(
      container: true,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: tone.background(s),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(tone.icon, color: fg),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(
                      context,
                    ).textTheme.titleMedium?.copyWith(color: fg),
                  ),
                ),
              ],
            ),
            for (final l in lines)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(l, style: TextStyle(color: fg)),
              ),
            ?child,
          ],
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(0, 16, 0, 8),
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(
        color: Theme.of(context).colorScheme.primary,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

void showMessage(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// Puts [text] on the clipboard. The app itself sends nothing anywhere.
Future<void> copyText(BuildContext context, String text, String what) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  await Clipboard.setData(ClipboardData(text: text));
  messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text('$what copied.')));
}

/// Asks for one line of text; returns null on cancel.
Future<String?> askText(
  BuildContext context, {
  required String title,
  required String label,
  String initial = '',
  String? hint,
  String action = 'Save',
}) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        decoration: InputDecoration(labelText: label, hintText: hint),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, c.text),
          child: Text(action),
        ),
      ],
    ),
  );
}

Future<bool> confirm(
  BuildContext context,
  String title,
  String body,
  String action,
) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(child: Text(body)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// The banners every tab shows when storage is not doing its job.
class StorageBanners extends StatelessWidget {
  const StorageBanners({
    required this.damaged,
    required this.saveError,
    required this.persistent,
    super.key,
  });

  final bool damaged;
  final String? saveError;
  final bool persistent;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (damaged)
          const Notice(
            tone: Tone.bad,
            title: 'The saved log could not be read',
            lines: [
              'It was not opened as empty and nothing will be written over '
                  'it. Open More to copy the damaged data out, then decide '
                  'whether to start a new log.',
            ],
          ),
        if (saveError != null) Notice(tone: Tone.bad, title: saveError!),
        if (!persistent)
          const Notice(
            tone: Tone.warn,
            title: 'This phone gave the app no storage',
            lines: ['Nothing you enter can be kept.'],
          ),
      ],
    );
  }
}
