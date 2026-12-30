// Makes assets/chinese/ordinary.txt: everyday words that lib/logic/cantonese.dart
// should leave alone, because swapping single characters would break them. 電視台
// is a TV station, not a TV table.
//
// Usage: dart tool/ordinary_words.dart path/to/jieba/dict.txt
// Get the dictionary (MIT) from `pip download jieba --no-binary :all:`.
//
// When a word on the list should change after all, add it to cantonese.txt as a
// pair and run this again.

import 'dart:io';

import 'package:conversion_cat/logic/cantonese.dart';

/// These change wherever they are. The other way around, words made with them
/// are Cantonese phrases, not ordinary words.
final alwaysMandarin = RegExp('[他她它您这那哪的了些吃喝看说讲谁啊着没在]');
final alwaysCantonese = RegExp('[佢哋嘅咗喺啲嗰乜嘢睇瞓攞揸搵嚟唔冇俾畀]');

void main(List<String> args) {
  String read(String name) => File('assets/chinese/$name').readAsStringSync();
  final characters = read('characters.txt'), pairs = read('cantonese.txt');
  // The same lists without the pairs that start with a single character.
  final phrases = pairs
      .split('\n')
      .map(
        (l) => l.startsWith(RegExp(r'[#\[]'))
            ? l
            : l.split(' ').where((p) => p.indexOf('=') != 1).join(' '),
      )
      .join('\n');
  final all = Cantonese(characters, pairs);
  final some = Cantonese(characters, phrases);
  final none = Cantonese(characters, '');

  final words = [
    for (final l in File(args[0]).readAsLinesSync())
      if (l.split(' ') case [final word, final count, ...final kind]
          when word.length > 1 &&
              RegExp(r'^[\u4e00-\u9fff]+$').hasMatch(word) &&
              // Names of people.
              !(kind.firstOrNull ?? '').startsWith('nr'))
        (word, int.parse(count)),
  ]..sort((a, b) => b.$2.compareTo(a.$2));
  final toMandarin = <String>[], toCantonese = <String>[];
  for (final (word, _) in words.take(30000)) {
    if (!alwaysCantonese.hasMatch(word) &&
        some.toMandarin(word) == word &&
        all.toMandarin(word) != word) {
      toMandarin.add(word);
    }
    final plain = none.toCantonese(word);
    if (!alwaysMandarin.hasMatch(word) &&
        some.toCantonese(word) == plain &&
        all.toCantonese(word) != plain) {
      toCantonese.add(word);
    }
  }
  File('assets/chinese/ordinary.txt').writeAsStringSync(
    'm ${toMandarin.join(' ')}\nc ${toCantonese.join(' ')}\n',
  );
  stdout.writeln('${toMandarin.length} ${toCantonese.length}');
}
