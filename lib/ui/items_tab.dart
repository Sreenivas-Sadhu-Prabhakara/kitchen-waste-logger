import 'package:flutter/material.dart';

import '../domain/model.dart';
import '../domain/money.dart';
import '../domain/names.dart';
import 'app_scope.dart';
import 'common.dart';
import 'theme.dart';

class ItemsTab extends StatelessWidget {
  const ItemsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final store = LogScope.of(context);
    final log = store.log;
    final items = [...log.items]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final unpriced = items.where((i) => i.priceMinor == null).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Each item has one unit and a cost per unit: what you pay for an '
          'ingredient, or the recipe cost of one portion of a dish. Waste is '
          'costed at the price saved with each entry.',
        ),
        const SizedBox(height: 12),
        if (unpriced > 0)
          Notice(
            tone: Tone.warn,
            title:
                '$unpriced ${unpriced == 1 ? 'item has' : 'items have'} '
                'no price',
            lines: const [
              'Their waste is logged but left out of every total and ranking.',
            ],
          ),
        FilledButton.icon(
          onPressed: store.damagedData != null
              ? null
              : () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(builder: (_) => const ItemScreen()),
                ),
          icon: const Icon(Icons.add),
          label: const Text('Add item'),
        ),
        const SizedBox(height: 12),
        if (items.isEmpty)
          const Text(
            'No items yet. Start with the things you throw away most: the '
            'rice, the curry of the day, the bread, the milk.',
          ),
        for (final i in items)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              title: Text(i.name),
              subtitle: Text(
                i.priceMinor == null
                    ? 'per ${i.unit.label} · no price'
                    : '${formatMoney(i.priceMinor!, log.currency)} per '
                          '${i.unit.label}',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => ItemScreen(item: i)),
              ),
            ),
          ),
        const SizedBox(height: 8),
        const Text(
          'To work out what one portion of a dish costs from its recipe, use '
          'the Recipe Costing & Plate Pricing tool, also part of Open MSME.',
        ),
      ],
    );
  }
}

/// Adds an item, or edits one.
class ItemScreen extends StatefulWidget {
  const ItemScreen({this.item, super.key});

  final Item? item;

  @override
  State<ItemScreen> createState() => _ItemScreenState();
}

class _ItemScreenState extends State<ItemScreen> {
  late final _name = TextEditingController(text: widget.item?.name ?? '');
  late final _price = TextEditingController(
    text: widget.item?.priceMinor == null
        ? ''
        : priceToInput(widget.item!.priceMinor!),
  );
  late Unit? _unit = widget.item?.unit;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final store = LogScope.read(context);
    final c = store.log.currency;
    final p = _price.text.trim().isEmpty ? null : parsePrice(_price.text);
    if (_unit == null) return setState(() => _error = 'Pick a unit.');
    if (p != null && !p.isOk) return setState(() => _error = p.error);
    final price = p?.value;
    final id = widget.item?.id ?? '';
    final List<Entry> left = id.isEmpty || price == widget.item!.priceMinor
        ? const []
        : store.entriesNotAt(id, price);
    final err = await store.saveItem(
      id: id,
      name: _name.text,
      unit: _unit!,
      priceMinor: price,
    );
    if (!mounted) return;
    if (err != null) return setState(() => _error = err);
    if (left.isNotEmpty && price != null) {
      final costed = left.where((e) => e.priceMinor != null).length;
      final ok = await confirm(
        context,
        'Re-cost ${left.length} past ${left.length == 1 ? 'entry' : 'entries'}?',
        '${left.length} ${_name.text.trim()} '
            '${left.length == 1 ? 'entry was' : 'entries were'} saved at '
            'another price ($costed at an old price, '
            '${left.length - costed} with no price). They keep the price they '
            'were saved with, which is right if the price has just changed.\n\n'
            'If the old price was wrong, re-cost them at '
            '${formatMoney(price, c)}/${_unit!.label}. This adds one correction '
            'for each; the originals stay in the log, marked replaced.',
        'Re-cost ${left.length}',
      );
      if (ok) {
        final r = await store.recost(
          left,
          price,
          'Re-costed at ${formatMoney(price, c)}/${_unit!.label}',
        );
        if (mounted && r.isNotEmpty) {
          return setState(() => _error = r.join(' '));
        }
      }
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final store = LogScope.of(context);
    final log = store.log;
    final editing = widget.item != null;
    final locked = editing && log.itemHasEntries(widget.item!.id);
    final alike = lookAlikes(_name.text, [
      for (final i in log.items)
        if (i.id != widget.item?.id) i.name,
    ]);
    return Scaffold(
      appBar: AppBar(title: Text(editing ? 'Edit item' : 'New item')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _name,
            autofocus: !editing,
            decoration: const InputDecoration(
              labelText: 'Item name',
              hintText: 'e.g. Veg biryani, Milk, Tomato',
            ),
            onChanged: (_) => setState(() => _error = null),
          ),
          if (alike.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Notice(
                tone: Tone.warn,
                title: 'Looks like: ${alike.join(', ')}',
                lines: const [
                  'If it is the same thing, use that item. Two names for one '
                      'thing split its waste in two.',
                ],
              ),
            ),
          const SizedBox(height: 16),
          DropdownButtonFormField<Unit>(
            initialValue: _unit,
            decoration: InputDecoration(
              labelText: 'Unit',
              helperText: locked
                  ? 'Fixed: this item already has entries in '
                        '${widget.item!.unit.label}.'
                  : 'Every quantity for this item is in this unit.',
              helperMaxLines: 2,
            ),
            items: [
              for (final u in Unit.values)
                DropdownMenuItem(value: u, child: Text(u.label)),
            ],
            onChanged: locked ? null : (u) => setState(() => _unit = u),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _price,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: _unit == null
                  ? 'Cost per unit (optional)'
                  : 'Cost per ${_unit!.label} (optional)',
              prefixText: log.currency.symbol,
              helperText: 'Leave empty if not known yet.',
            ),
            onChanged: (_) => setState(() => _error = null),
          ),
          const SizedBox(height: 16),
          if (_error != null) Notice(tone: Tone.bad, title: _error!),
          FilledButton(onPressed: _save, child: const Text('Save item')),
          if (editing && !locked) ...[
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () async {
                final err = await store.deleteItem(widget.item!.id);
                if (!context.mounted) return;
                if (err != null) return setState(() => _error = err);
                Navigator.pop(context);
              },
              child: const Text('Delete item'),
            ),
          ],
        ],
      ),
    );
  }
}
