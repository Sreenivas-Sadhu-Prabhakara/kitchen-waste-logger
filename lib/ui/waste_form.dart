import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../domain/model.dart';
import '../domain/money.dart';
import '../domain/numbers.dart';
import '../domain/replay.dart';
import 'app_scope.dart';
import 'common.dart';
import 'theme.dart';

/// Item, quantity, reason: the ten-second entry. Also used, filled in, to
/// correct an entry ([original] set), when it asks why as well.
class WasteForm extends StatefulWidget {
  const WasteForm({this.original, this.onSaved, super.key});

  final Entry? original;
  final VoidCallback? onSaved;

  @override
  State<WasteForm> createState() => _WasteFormState();
}

class _WasteFormState extends State<WasteForm> {
  final _qty = TextEditingController();
  final _date = TextEditingController();
  final _note = TextEditingController();
  final _why = TextEditingController();
  final _find = TextEditingController();
  String? _itemId;
  Reason? _reason;
  List<String> _problems = const [];

  bool get _correcting => widget.original != null;

  @override
  void initState() {
    super.initState();
    final o = widget.original;
    if (o != null) {
      _itemId = o.itemId;
      _reason = o.reason;
      _qty.text = formatFixed(o.qtyMilli, 3);
      _date.text = o.date;
      _note.text = o.note;
    }
  }

  @override
  void dispose() {
    for (final c in [_qty, _date, _note, _why, _find]) {
      c.dispose();
    }
    super.dispose();
  }

  void _pickItem(Item item, WasteLog log) {
    setState(() {
      final old = _itemId == null ? null : log.itemById(_itemId!);
      // A quantity typed for one unit must not carry over to another.
      if (old != null && old.unit != item.unit) _qty.clear();
      _itemId = item.id;
      _problems = const [];
    });
  }

  /// Items, most recently logged first, then by name.
  List<Item> _ordered(WasteLog log) {
    final last = <String, String>{};
    for (final e in log.entries) {
      if (e.kind == EntryKind.waste) last[e.itemId] = e.recordedAt;
    }
    final list = [...log.items]
      ..sort((a, b) {
        final c = (last[b.id] ?? '').compareTo(last[a.id] ?? '');
        return c != 0
            ? c
            : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    final f = _find.text.trim().toLowerCase();
    return f.isEmpty
        ? list
        : list.where((i) => i.name.toLowerCase().contains(f)).toList();
  }

  Future<void> _save() async {
    final store = LogScope.read(context);
    final log = store.log;
    final q = parseDecimal(_qty.text, 3, maxWhole: maxQtyMilli ~/ 1000);
    final problems = <String>[
      if (_itemId == null) 'Pick an item.',
      if (!q.isOk) 'Quantity: ${q.error}',
      if (_reason == null) 'Pick a reason.',
      if (_correcting && _why.text.trim().isEmpty)
        'Say why it is being corrected.',
    ];
    if (problems.isNotEmpty) {
      setState(() => _problems = problems);
      return;
    }
    final item = log.itemById(_itemId!)!;
    // A quantity far above anything logged for this item before is most
    // often grams typed into a kg item. Ask before saving it.
    final previous = [
      for (final e in effectiveEntries(log.entries))
        if (e.kind == EntryKind.waste &&
            e.itemId == item.id &&
            e.id != widget.original?.id)
          e.qtyMilli,
    ];
    if (previous.isNotEmpty) {
      final most = previous.reduce((a, b) => a > b ? a : b);
      if (q.value! > most * 10) {
        final ok = await confirm(
          context,
          'Is ${formatFixed(q.value!, 3)} ${item.unit.label} right?',
          'That is more than 10 times the largest ${item.name} entry so far '
              '(${formatFixed(most, 3)} ${item.unit.label}). '
              'The quantity is in ${item.unit.label}.',
          'Save anyway',
        );
        if (!ok || !mounted) return;
      }
    }
    final result = _correcting
        ? await store.correct(
            widget.original!.id,
            itemId: item.id,
            qtyMilli: q.value!,
            reason: _reason,
            date: _date.text,
            note: _note.text,
            why: _why.text,
          )
        : await store.logWaste(
            itemId: item.id,
            qtyMilli: q.value!,
            reason: _reason,
            date: _date.text,
            note: _note.text,
          );
    if (!mounted) return;
    if (result.isNotEmpty) {
      setState(() => _problems = result);
      return;
    }
    final saved = store.log.entries.last;
    final cost = saved.costMilliMinor;
    showMessage(
      context,
      'Saved: ${formatFixed(saved.qtyMilli, 3)} ${item.unit.label} '
      '${item.name}, ${saved.reason!.label}, '
      '${cost == null ? 'no price' : formatCost(cost, store.log.currency)}.',
    );
    // Nothing carries over to the next entry, not even the date.
    setState(() {
      _itemId = null;
      _reason = null;
      _problems = const [];
      for (final c in [_qty, _date, _note, _why, _find]) {
        c.clear();
      }
    });
    widget.onSaved?.call();
  }

  @override
  Widget build(BuildContext context) {
    final store = LogScope.of(context);
    final log = store.log;
    final item = _itemId == null ? null : log.itemById(_itemId!);
    final items = _ordered(log);
    final theme = Theme.of(context);
    final q = parseDecimal(_qty.text, 3, maxWhole: maxQtyMilli ~/ 1000);
    final price = _correcting && item?.id == widget.original!.itemId
        ? widget.original!.priceMinor
        : item?.priceMinor;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('What was thrown away?', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        if (log.items.length > 8)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: TextField(
              controller: _find,
              decoration: const InputDecoration(
                labelText: 'Find item',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final i in items)
              ChoiceChip(
                label: Text('${i.name} (${i.unit.label})'),
                selected: i.id == _itemId,
                onSelected: (_) => _pickItem(i, log),
              ),
          ],
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _qty,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
          ],
          decoration: InputDecoration(
            labelText: item == null
                ? 'Quantity'
                : 'Quantity in ${item.unit.label}',
            suffixText: item?.unit.label,
            errorText: _qty.text.isNotEmpty && !q.isOk ? q.error : null,
            errorMaxLines: 3,
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 16),
        Text('Why?', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final r in Reason.values)
              Tooltip(
                message: r.help,
                child: ChoiceChip(
                  label: Text(r.label),
                  selected: r == _reason,
                  onSelected: (_) => setState(() => _reason = r),
                ),
              ),
          ],
        ),
        if (_reason != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(_reason!.help),
          ),
        const SizedBox(height: 16),
        TextField(
          controller: _date,
          keyboardType: TextInputType.datetime,
          decoration: InputDecoration(
            labelText: 'Day of the waste (yyyy-mm-dd)',
            hintText: 'Leave empty for today, ${store.today()}',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _note,
          decoration: const InputDecoration(labelText: 'Note (optional)'),
        ),
        if (_correcting) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _why,
            decoration: const InputDecoration(
              labelText: 'Why is it being corrected? (required)',
            ),
          ),
        ],
        const SizedBox(height: 16),
        if (item != null && q.isOk)
          price == null
              ? Notice(
                  tone: Tone.warn,
                  title: '${item.name} has no price',
                  lines: const [
                    'It will be saved uncosted and left out of every total '
                        'until a price is set in Items and it is re-costed.',
                  ],
                )
              : Notice(
                  tone: Tone.info,
                  title:
                      '= ${formatCost(costMilli(q.value!, price), log.currency)}',
                  lines: [
                    '${formatFixed(q.value!, 3)} ${item.unit.label} × '
                        '${formatMoney(price, log.currency)}/${item.unit.label}'
                        '${_correcting && item.id == widget.original!.itemId ? ', the price saved with the original' : ''}',
                  ],
                ),
        if (_problems.isNotEmpty)
          Notice(tone: Tone.bad, title: 'Not saved', lines: _problems),
        FilledButton.icon(
          onPressed: store.damagedData != null ? null : _save,
          icon: const Icon(Icons.check),
          label: Text(_correcting ? 'Save correction' : 'Save to the log'),
        ),
      ],
    );
  }
}
