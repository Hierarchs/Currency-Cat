# Conversion Cat

An offline-first converter for iPhone and Android, built with Flutter.

**Built so far:** currency (152 currencies), precious metals, baking and volume,
weight and distance, a bill splitter with saved history, and folders that keep
conversions together and add them up. A placeholder cat mascot dresses for each
section.
The home screen shows saved favorites and what the pinned currencies are worth.
Along the top are a calculator, whose answer can go straight into the open screen,
and a drop-down menu of everything, grouped into Travel, Cooking and General.
Every converter says what one is worth, such as "1 USD = 0.93 EUR".
Settings has light and dark, pinned currencies, the widget and backups.
Bill splits can be filed in folders, counting one person's share or all of it.
On Android there's a home screen widget with number keys, which converts without
opening the app. It can be switched to any converter and unit. A translator covers English, Spanish, Mandarin, Cantonese, French,
German, Korean and Japanese, and works offline once a language is downloaded. It
also translates photos of signs and menus, writing the translation over the words.
The bill splitter can read a photo of a receipt, and split it by who had what.
Groups show what each friend spent and who owes whom, and can be shared with a code
once a free database is set up.
Everything can be saved to a backup file and restored on another phone.

**Planned:** iPhone widget, final mascot art.

## Run it

    flutter pub get
    flutter run
    flutter test

## How rates work

- `assets/rates.json` ships with the app, so it works offline from first launch.
- New rates come from [currency-api](https://github.com/fawazahmed0/exchange-api)
  (free, no key), with a second host as a fallback. No personal data is sent.
- The app checks when opened. On Android a background job checks every four hours
  too, and using the widget checks when its rates are from another day.
  iPhone background updates are not set up yet.
- A failed or broken download never replaces saved rates.

## The Android widget

- Android doesn't allow text boxes in widgets, so each key is a button. Tapping
  the name at the top picks another converter, and tapping a unit changes it. The
  small size only steps through favorites.
- `lib/logic/widget_deck.dart` writes down everything it can convert, and
  `lib/data/home_widget.dart` hands that over whenever favorites, pinned
  currencies or rates change.
- The rates it shows are kept fresh by the app's own background job. The widget
  starts that job itself when its rates are from another day, at most once an hour.
- `ConverterWidget.kt` draws it in three sizes, and `WidgetDeck.kt` does the
  picking, typing and math. Its answers must read the same as the app's, so both sides are
  tested against `android/app/src/test/resources/widget_cases.json`.
- Android tests: `flutter build apk` once, then in `android` run
  `./gradlew :app:testDebugUnitTest`.

## The translator

- Translation is powered by Google Translate, through
  [ML Kit](https://developers.google.com/ml-kit/language/translation), which runs
  on the phone. See Google's [Cloud Translation](https://cloud.google.com/translate)
  site for more.
- Each language is a download of 35 to 48 MB. English comes built in, and Google
  goes through it to get between two other languages.
- To add a language, add a line to `lib/logic/language.dart`.
- [Google's rules](https://developers.google.com/ml-kit/language/translation/translation-terms)
  require its badge beside every translation, the words "Translate with Google"
  on whatever starts one, and a mention of Google Translate with a link to Cloud
  Translation in the store description.
- The words stay on the phone, but ML Kit sends Google
  [technical details](https://developers.google.com/ml-kit/android-data-disclosure).
  The store's data safety form has to say so.

### Cantonese

- Google's translator only has Mandarin on the phone. `lib/logic/cantonese.dart`
  turns written Cantonese into Mandarin before Google sees it, and Google's
  Mandarin into Cantonese after. Both use the one Chinese download.
- The words are in `assets/chinese/cantonese.txt`, one `from=to` pair each. The
  longest match wins, so a wrong translation is fixed by adding the whole phrase.
  Word order and grammar are the rules in `cantonese.dart`.
- `assets/chinese/characters.txt` turns traditional characters into simplified
  ones and back. `tool/chinese_characters.py` makes it from
  [OpenCC](https://github.com/BYVoid/OpenCC) (Apache 2.0).
- `assets/chinese/ordinary.txt` is words to leave alone, because one character of
  them is on the list. `tool/ordinary_words.dart` makes it from
  [jieba](https://github.com/fxsjy/jieba)'s dictionary (MIT). Run it again after
  changing `cantonese.txt`.
- On 120 sentences from [Tatoeba](https://tatoeba.org), measured before any of
  them were used to improve the lists, this doubled the score of Google alone
  (BLEU 23 instead of 11).
  Short everyday sentences come out well, and slang and long ones often don't.
  佢 always becomes "he", because Cantonese doesn't say.
- A photo counts as Cantonese when it has a word that Mandarin doesn't use.
- Google's reader doesn't know 冇, "there isn't any", and takes it for 有, "there
  is". `lib/logic/mou.dart` looks at the picture to tell them apart.

### Chinese menus

- Google's small model is bad at dishes: 叉烧饭, barbecue pork rice, becomes
  "Forklift". So `lib/logic/dishes.dart` reads menu lines before Google does.
- `assets/chinese/dishes.txt` has the names. `[dishes]`, `[drinks]` and
  `[headings]` are whole names. The other sections are the parts most dishes are
  put together from: how it's cooked, what's in it, and what it comes with.
- A line only counts as a dish when every character of it is on the list, so
  signs and sentences are left to Google.
- In a sentence, the names on the list go to Google in English, and it leaves
  them as they are. Other languages are translated from the English name.
- To fix or add a dish, add a line in simplified characters. The tests check that
  the list stays tidy.

## Groups

- `lib/logic/group.dart` has the people, the spending, who owes whom, and how
  two copies of a group are matched up. All sums are in whole cents. Every phone
  works out the same numbers.
- Groups are saved on the phone, so everything works without internet.
  `lib/data/group_store.dart` marks what changed and sends it when it can: right
  away, every 10 seconds while the group is open, when the app opens, and on
  Android in the background once there's internet.
- Every expense can have comments. The app sends no notifications, so each phone
  keeps track of which ones its owner has read and marks the rest as new.
- If two people change the same thing without internet, the one sent last stays.
  Deleted spending is only marked online, so it can be undone. A deleted comment
  loses its words.
- There are no accounts. Whoever knows a group's 9-character code can see and
  change it. Codes can't be listed, and there are ten trillion of them.

### Turning on sharing

Groups are shared through a [Firebase](https://firebase.google.com) Realtime
Database. The free plan needs no payment card and allows 100 phones with a group
open at the same time, 1 GB stored and 360 MB downloaded a day. When that's used
up it stops until the next day, and phones keep their changes until then.

1. Make a project in the [Firebase console](https://console.firebase.google.com).
   Google Analytics isn't needed.
2. Open Databases & Storage, then Realtime Database, and create one in locked
   mode.
3. Under Rules, replace everything with `firebase/database.rules.json` and
   publish.
4. Put the link shown under Data in `groupsLink` in `lib/data/group_server.dart`,
   or build with `--dart-define=GROUPS_LINK=https://...`.

Without a link, the app hides everything about sharing.

### Testing with the real rules

`test/group_online_test.dart` runs two phones against Firebase's own test server,
and tries to break in. It's skipped unless the server is running, which needs Java
25 or newer:

```
firebase emulators:start --only database --project demo-cat
FIREBASE_TEST_SERVER=127.0.0.1:9000 flutter test test/group_online_test.dart
```

## Reading photos

- Google's [text recognition](https://developers.google.com/ml-kit/vision/text-recognition/v2)
  runs on the phone. Its models come with the app, so it always works offline.
  They add about 14 MB on Android.
- The phone's own camera and picture apps do the picking, so the app needs no
  camera or storage permission. If Android closes the app while the camera is
  open, `Shell` picks the photo up again.
- `lib/logic/photo_text.dart` splits a photo into sentences to translate.
- `lib/logic/receipt.dart` works out rows, items, tax, tip and total, mostly by
  finding the numbers that add up. The user checks them before they're used.
- Both are tested with what Google's reader found in made-up pictures. See
  `test/photos`.
- On iPhone the reader only knows Latin letters so far, and
  `LatinOCRResources.bundle` still has to be added to the Xcode project, as the
  [plugin](https://pub.dev/packages/google_mlkit_text_recognition) explains.

## Backups

- `lib/logic/backup.dart` is the file: plain JSON, not encrypted. Restoring
  either adds to what's there or replaces it, and what was there is kept for 30
  days. Rates and downloaded languages are left out.
- Old files have to keep opening, so only ever add to the format. Raise its
  number when older versions of the app couldn't read it any more.
- The phone's own file screens do the saving and opening, so there's no
  permission to ask for.
- Android also backs up apps by itself, when that's on in the phone's settings.
  `res/xml/backup.xml` limits it to the app's own saved data, a few kilobytes.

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
