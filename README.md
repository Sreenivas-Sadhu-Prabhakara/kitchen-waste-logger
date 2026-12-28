# Kitchen Waste Logger

A ten-second phone log of kitchen waste for cafes, cloud kitchens, canteens and caterers.
Log the item, the quantity and the reason. Each entry is costed at your own prices, and the
app shows weekly trends with the single biggest leak named. Offline, on the phone, no
account.

Part of [Open MSME](https://sreenivas-sadhu-prabhakara.github.io/openmsme/) (catalog entry
MSME-106). Explainer site: [docs/index.html](docs/index.html).

## What it does

- **Items.** Each item has a name, one unit (kg, g, L, ml, portion, pcs) and an optional
  cost per unit, in whole paise or centavos. For an ingredient the cost is its purchase
  price; for a dish it is the recipe cost of one portion.
  - Names are matched ignoring case, spaces and punctuation, so "Rice" and "rice." cannot
    both exist. Look-alikes ("Tomato" and "Tomatoes", "Tamato") are shown when adding.
  - The unit is fixed once an item has entries.
- **The log.** Each entry records:
  - the item and the quantity, in that item's unit, to three decimals;
  - the reason: spoilage, overproduction, plate waste, prep & trim, mistake or other.
    There is no default reason;
  - the day of the waste (blank means today, read at the moment of saving);
  - an optional note.

  The cost is shown before saving. A quantity more than 10 times the largest so far for the
  item asks for confirmation (usually grams typed into a kg item). Nothing carries over to
  the next entry.
- **"Nothing wasted today".** A deliberate, confirmed mark for a day that was checked, so a
  quiet day is not confused with a forgotten one. If waste is logged that day afterwards,
  the mark is struck out in the same save, with the reason recorded.
- **Append-only.** Entries are never edited or deleted:
  - A correction is a new entry that names the one it replaces and says why.
  - A strike-out is a new entry with a reason.
  - The original stays in the log and in the CSV, marked.
  - Totals are worked out from the entries each time, as a set, so a correction saved late
    gives the same totals as one saved straight away.
  - The day of the waste and the time of saving are separate fields.
- **Prices.** Each entry stores the unit price it was costed at. Changing an item's price
  does not change past entries. Before the change is saved, the app counts the entries at
  another price (and those with no price) and offers to re-cost them. A re-cost appends one
  correction per entry, with the reason. Correcting an entry's quantity keeps the price it
  was saved at.
- **Trends** (This week, Last week, or the last 28 days):
  - Costed waste by item and reason, dearest first, with each one's share.
  - The biggest leak, named with its share of costed waste. A tie is reported as a tie.
  - By reason.
  - This week's full days so far against the **same weekdays** of last week (Monday to
    yesterday). Today is left out until it is over, so half a day is never set against a
    whole one; on a Monday there is nothing to compare yet.
  - Week by week, Monday to Sunday, with days logged out of days elapsed.
- **Cautions that travel with every total.** Uncosted entries are counted and named, and
  left out of totals and rankings. Days with nothing logged are counted. A week-on-week drop
  next to fewer days logged is flagged. "Nothing logged" is never worded as "no waste".
- **Copy out.** A plain-text weekly summary and a CSV of every entry go to the clipboard.
  The CSV includes replaced and struck-out entries with their status, and a leading
  `= + - @` is defused against spreadsheet formulas.
- **Surplus-food pointer.** Under More, and on the leak card when overproduction is the
  biggest leak, the app points to FSSAI's surplus-food pathway (see the rules table).

## Who it's for

Owners and head cooks of small food businesses in India and the Philippines: cafes, cloud
kitchens, office and college canteens, caterers. They know waste is costing them but cannot
tell spoilage from overproduction from plate waste.

## The named rules it refers to

The app prints no statutory rate, threshold or deadline. It only points to these, as
optional pathways for safe surplus food:

| Rule or programme | What the app says about it | Source (checked 29 Dec 2026) |
|---|---|---|
| Food Safety and Standards (Recovery and Distribution of Surplus Food) Regulations, 2019 (FSSAI notification REG/11/27/Surplus Food/FSSAI-2017, dated 26 Jul 2019) | Sets the duties of food donors and of the organisations that collect and distribute surplus food free of cost; bars distribution after shelf life. Read them before donating. | [FSSAI press release, 6 Aug 2019](https://www.fssai.gov.in/upload/uploadfiles/files/Press_Release_Gazette_Notification_Surplus_Food_06_08_2019.pdf); [FAOLEX summary](https://leap.unep.org/en/countries/in/national-legislation/food-safety-and-standards-recovery-and-distribution-surplus-food) |
| FSSAI "Save Food, Share Food, Share Joy" and the Indian Food Sharing Alliance (IFSA), launched 13 Dec 2017 | Connects kitchens with food recovery organisations. | [FSSAI page](https://www.fssai.gov.in/cms/save-food--share-food--share-joy.php); [sharefood.fssai.gov.in](https://sharefood.fssai.gov.in/about.html) |
| Philippines | No donation rule is named. The app says to ask the city or municipal health office. | Not researched; deliberately left out. |

Not checked: the regulations' final in-force date. Reports give 1 July 2020, and later an
extension to 1 January 2021. The app states neither. Later amendments were not checked
either.

## Install and run

Flutter 3.44 or newer. The repository holds the app code only. Add the platforms once:

```sh
flutter create --platforms=android,ios .   # once
flutter pub get
flutter run
flutter test
flutter analyze
```

One plugin, `shared_preferences`, keeps the log in the phone's own app storage. There is no
other dependency.

## Scope and accuracy: what it does NOT do

- **No prices of its own.** Every cost is one you typed. An item with no price is logged
  but left out of every total, and the app says so next to each total.
- **Money.** Amounts are integers: paise or centavos for prices. An entry's cost is quantity
  (thousandths of a unit) × price, so it is exact in thousandths of a paisa. Costs are
  summed exactly and rounded half up to the paisa only when shown. An amount above zero that
  rounds to nothing shows as "under ₹0.01". Shares are rounded down to 0.1%.
- **Weeks** run Monday to Sunday, in the phone's local date.
- **Not an official record.** It is not an FSSAI or any other statutory register, and the
  CSV is this app's own layout. It does not judge whether food is safe to donate.
- **Not tamper-evident.** Entries are append-only in the app, but there is no cryptographic
  seal. Anyone with access to the phone's app storage could alter the file.
- **No backup and no sync.** The log is on one phone. Anyone who can open the app on that
  phone can read it, and the app sends nothing anywhere. Copy the CSV out as your copy.
- **Damaged storage.** A stored log that is empty, cut off, unreadable, or holds a negative
  quantity or price is not opened as empty or partly read. It is kept untouched, can be
  copied out, and nothing is written until you choose to start again.
- **Food cost percentage.** It does not compute waste as a percentage of food purchases.
  For dish costs per portion, use Recipe Costing & Plate Pricing (Open MSME).

## Licence

MIT. See [LICENSE](LICENSE).
