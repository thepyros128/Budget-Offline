# Shared data format between the budget app and the "קניות לבית" shopping app

Both apps read and write the **same Firestore budget**: `budgets/main/…` (project set in `lib/config.dart`).
They never talk to each other directly. This file is the contract: check it before changing stores, purchases or categories.

## Shared documents

| Document | Written by | Read by | Fields |
|---|---|---|---|
| `settings/store_<id>` | both | both | `type='shop_store'`, `name`, `order` (number), `deleted` |
| `items/shop_<product>_<n>` | shopping | budget | `ym` ('YYYY-MM'), `categoryId`, `day` (1–31 or null), `note` ('product – store' or 'product'), `agorot` (integer), `store`, `source='courses'`, `deleted` |
| `items/shop_rcpt<receipt>_<n>` | shopping | budget | photographed receipt: **one line per receipt and per budget category**, same fields as above; `note` = 'קבלה – store' (or 'קבלה' without a store), `agorot` = total of the receipt's purchases in that category. Products of a receipt have **no** line of their own (no double counting). |
| `items/<id>` (purchases entered in the budget) | budget | shopping (totals) | `ym`, `categoryId`, `day`, `note`, `agorot`, `store`, `deleted` |
| `entries/<ym>_<category>` | budget (shopping: only to keep an amount already typed) | both | `ym`, `categoryId`, `agorot` (or null), `deleted` |
| `categories/<id>` | budget | shopping (read only) | `name`, `kind` ('income'/'expense'), `order`, `archived`, `deleted` |
| `settings/shop_sec_*`, `shop_p_*`, `shop_img_*`, `shop_h_*`, `shop_rcpt_*` | shopping | budget reads only `store` of `shop_product` | shopping only |
| `settings/tab_*`, `settings/tabimg_*` (photos of receipts in the budget tabs, `type='tab_image'`), `settings/labels` | budget | — | budget only |

In the budget, a shopping line (`source='courses'`) appears in its category's calculator, under its store (`store`; empty = "no store"), with the note shown without "– store" (e.g. "קבלה").

Groceries category (קניות): id **`def_exp_05`** (the budget also recognises it by name). A budget category named after a store receives that store's purchases directly.

## Rules

1. Never rename or remove an existing field or id (`shop_store`, `source='courses'`, `store`, `def_exp_05`, the `store_` and `shop_` prefixes…). New fields are allowed only if **optional**.
2. Delete = `deleted: true`, never remove the document.
3. Update = rewrite the whole document keeping its other fields (`{...old, change}`).
4. Amounts in agorot (integers), months as `YYYY-MM`, store names trimmed.
5. `updatedAt` is set by the server (`REQUEST_TIME`); never write it by hand. Last write wins, per document.
6. Each app ignores unknown `settings` types and unknown fields.
7. A cell's amount = sum of its purchases if any, otherwise `entries`. Before the first purchase is added to a cell that already has an amount, that amount becomes a purchase row.
8. The offline builds have no sync: this contract does not apply to them.
