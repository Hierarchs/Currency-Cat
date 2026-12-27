# Conversion Cat

An offline-first converter for iPhone and Android, built with Flutter.

**Built so far:** currency (152 currencies), precious metals, baking, weight,
distance and volume, a bill splitter with saved history, and folders that keep
conversions together and add them up. A placeholder cat mascot dresses for each
section.
The home screen shows saved favorites. Along the top are a drop-down menu of
everything and a calculator, whose answer can go straight into the open screen.
Bill splits can be filed in folders, counting one person's share or all of it.

**Planned:** home screen widget, translator, receipt scanning,
friend groups, final mascot art.

## Run it

    flutter pub get
    flutter run
    flutter test

## How rates work

- `assets/rates.json` ships with the app, so it works offline from first launch.
- New rates come from [currency-api](https://github.com/fawazahmed0/exchange-api)
  (free, no key), with a second host as a fallback. No personal data is sent.
- The app checks when opened. On Android a daily background job checks too.
  iPhone background updates are not set up yet.
- A failed or broken download never replaces saved rates.

## Layout

- `lib/logic`: conversions and number formatting, no UI. `conversion.dart` is one
  complete conversion, which is what a favorite saves. `split.dart` does the bill
  math in whole cents so shares always add up. `folder.dart` keeps conversions
  with the rates from the day they were made. `calculator.dart` is the calculator.
- `lib/data`: saving, downloading and app settings
- `lib/screens`, `lib/widgets`: the interface. `shell.dart` holds the top bar
  and menu, and `tool.dart` lists every tool. `cat.dart` holds the mascot, with
  each outfit as its own layer. `common.dart` has the page layout and cards, and
  `motion.dart` the animations.
- `lib/theme.dart`: colors, shapes and type. The font is DM Sans (OFL), with
  thirds and eighths added since it has none of its own.

Android release builds are signed with a debug key. Set up a real signing key
before publishing to the Play Store.
