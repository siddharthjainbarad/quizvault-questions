# QuizVault question bank

Questions live here, split by category and subcategory. `dart run tool/bank.dart build` turns them into `dist/` (one file per category plus `manifest.json`). The QuizVault app downloads updates from `dist/` on this repo's `main` branch, so the repo must be public.

The full contract (formats, rules, ids, the future `add-questions` skill) is in [`SPEC.md`](SPEC.md).

## Add or edit questions
- **Easiest:** open `tool/question_studio.html` in Chrome or Edge, click **Open bank folder**, and pick this `question_bank` folder. You can search, filter, edit, add (ids are filled in for you) and save. Problems show in red as you type.
- **By hand:** edit `categories/<category>/<subcategory>.json`. Get new ids with `dart run tool/bank.dart next-id <subcategoryId> [count]`. Never change or reuse an existing id.

## Commands (run in this folder)
```
dart pub get
dart run tool/bank.dart validate      # must say 0 errors before you commit
dart run tool/bank.dart build         # refresh dist/ (CI checks it's up to date)
dart run tool/bank.dart stats [categoryId]
dart run tool/bank.dart new-category food_world "Food & Drink" --icon 🍕 --color #E65100 --level 2
dart run tool/bank.dart new-sub food_world street_food "Street food" --icon 🌮
dart test                             # tool tests
```

## Layout
```
categories/<categoryId>/_category.json      name, icon, colour, unlock level, timer, points, order
categories/<categoryId>/<subId>.json        { id, name, icon, color, questions: [...] }
maps/                                       SVGs for map questions
dist/                                       generated; never edit by hand
tool/bank.dart                              the CLI
tool/question_studio.html                   offline editor
```
