import 'dart:io';

import 'package:conversion_cat/data/translator.dart';
import 'package:conversion_cat/logic/cantonese.dart';
import 'package:conversion_cat/logic/dishes.dart';
import 'package:conversion_cat/logic/language.dart';
import 'package:flutter_test/flutter_test.dart';

import 'translate_test.dart' show FakeEngine;

String _read(String name) =>
    File('assets/chinese/$name.txt').readAsStringSync();

final list = _read('dishes');
final dishes = Dishes(list);
final cantonese = Cantonese(
  _read('characters'),
  _read('cantonese'),
  _read('ordinary'),
);

String? read(String line) => dishes.read(cantonese.toSimplified(line));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('names from the list', () {
    for (final (line, name) in [
      ('叉烧饭', 'Barbecue pork rice'),
      ('叉燒飯', 'Barbecue pork rice'),
      // The photo reader mixes up 叉 and 又.
      ('又燒飯', 'Barbecue pork rice'),
      ('乾炒牛河', 'Stir-fried beef noodles'),
      ('宫保鸡丁', 'Kung Pao chicken with peanuts'),
      ('蚂蚁上树', 'Glass noodles with minced pork'),
      ('菠蘿包', 'Pineapple bun (no pineapple)'),
      ('狗肉', 'Dog meat'),
      ('例湯', 'Soup of the day'),
    ]) {
      test(line, () => expect(read(line), name));
    }
  });

  group('names put together', () {
    for (final (line, name) in [
      ('番茄牛腩飯', 'Tomato and beef brisket rice'),
      ('青椒土豆丝', 'Shredded potato with green pepper'),
      ('葱姜炒蟹', 'Stir-fried crab with ginger and scallions'),
      ('土豆炖牛肉', 'Stewed beef with potato'),
      ('玉米排骨汤', 'Corn and pork rib soup'),
      ('猪肉白菜水饺', 'Pork and cabbage dumplings'),
      ('豉椒炒牛肉', 'Stir-fried beef in black bean and pepper sauce'),
      ('酸菜炒肉丝', 'Stir-fried shredded pork with pickled greens'),
      ('招牌叉燒飯', 'Signature barbecue pork rice'),
      ('四川麻婆豆腐', 'Sichuan-style mapo tofu (spicy)'),
      ('四川北京烤鸭', 'Sichuan-style Peking duck'),
      ('凍檸茶', 'Iced lemon tea'),
      ('冰西瓜汁', 'Iced watermelon juice'),
      ('鱼香肉丝盖饭', 'Shredded pork in spicy garlic sauce (no fish), with rice'),
      ('蘑菇汤', 'Mushroom soup'),
      ('加蛋', 'Extra egg'),
    ]) {
      test(line, () => expect(read(line), name));
    }
  });

  group('the rest of the line', () {
    for (final (line, name) in [
      (r'叉燒飯 $52', r'Barbecue pork rice $52'),
      (r'叉燒飯......$52', r'Barbecue pork rice $52'),
      ('米饭 2元', 'Steamed rice 2 yuan'),
      ('叉燒飯 52蚊', 'Barbecue pork rice 52 dollars'),
      ('大闸蟹 88元/只', 'Steamed hairy crab 88 yuan each'),
      ('12. 蛋炒饭', '12. Egg fried rice'),
      ('A3、蛋炒饭', 'A3、Egg fried rice'),
      ('时蔬（大）', 'Seasonal vegetables (large)'),
      ('奶茶(凍/熱)', 'Milk tea (iced / hot)'),
      ('可乐/雪碧', 'Coke / Sprite'),
      ('叉烧饭、烧鸭饭', 'Barbecue pork rice, Roast duck rice'),
      ('炸鸡配薯条', 'Fried chicken with French fries'),
    ]) {
      test(line, () => expect(read(line), name));
    }
  });

  group('leaves everything else to Google', () {
    for (final line in [
      '小心地滑', '今天休息', '今日冇魚賣', '唔該排隊', '呢度唔准食煙', '川香小馆', //
      '我想点一个叉烧饭', '牛仔', '珍珠', '面', '鸡', '38元', r'$58', '', ' ', '(大)',
      '水电站', '面条先生的店', 'Hello', '生日快乐', '茶水间', '青岛',
    ]) {
      test(line, () => expect(read(line), isNull));
    }
  });

  test('puts the names into sentences for Google', () {
    for (final (sentence, sent) in [
      ('我不要夫妻肺片', '我不要sliced beef and tripe in chili oil'),
      ('我想点一个叉烧饭', '我想要一个barbecue pork rice'),
      ('我要点宫保鸡丁', '我想要Kung Pao chicken with peanuts'),
      ('你们有没有鱼香肉丝？', '你们有没有shredded pork in spicy garlic sauce？'),
      // Nothing on the list, and too short to be sure.
      ('几点开门？', '几点开门？'),
      ('我想点菜', '我想点菜'),
      ('我喜欢吃火锅', '我喜欢吃火锅'),
    ]) {
      expect(dishes.forGoogle(sentence).$1, sent);
    }
    expect(
      Dishes.tidy('I want a BARBECUE PORK Rice', ['barbecue pork rice']),
      'I want a barbecue pork rice',
    );
    expect(Dishes.tidy('Milk TEA is good', ['milk tea']), 'Milk tea is good');
  });

  test('the list is tidy', () {
    final seen = <String>{};
    var section = '';
    for (final line in list.trim().split('\n')) {
      if (line.isEmpty || line.startsWith('#')) continue;
      if (line.startsWith('[')) {
        section = line;
        continue;
      }
      final [names, meaning] = line.split('=');
      for (final name in names.split(' ')) {
        expect(name, isNotEmpty, reason: line);
        expect(seen.add('$section$name'), isTrue, reason: '$name twice');
        // Lines are turned into simplified characters before they're looked up.
        expect(cantonese.toSimplified(name), name);
      }
      expect(meaning.trim(), meaning);
      if (section != '[cuts]') expect(meaning, isNotEmpty, reason: line);
      if ({'[dishes]', '[drinks]', '[headings]'}.contains(section)) {
        expect(meaning[0], meaning[0].toUpperCase(), reason: line);
        for (final name in names.split(' ')) {
          if (name.length > 1) expect(dishes.read(name), meaning);
        }
      }
    }
    expect(seen.length, greaterThan(1500));
  });

  group('the translator', () {
    Future<(String, List<String>)> translate(
      String text,
      Language from,
      Language to,
    ) async {
      final engine = FakeEngine({...Language.values});
      final translator = Translator(engine);
      await translator.check();
      return (await translator.translate(text, from, to), engine.asked);
    }

    test('knows a menu without asking Google', () async {
      for (final from in [Language.mandarin, Language.cantonese]) {
        final (text, asked) = await translate(
          '叉燒飯\n凍檸茶',
          from,
          Language.english,
        );
        expect(text, 'Barbecue pork rice\nIced lemon tea');
        expect(asked, isEmpty);
      }
    });

    test('gets to other languages from the English name', () async {
      final (text, asked) = await translate(
        '叉燒飯',
        Language.cantonese,
        Language.spanish,
      );
      expect(asked, ['Barbecue pork rice']);
      expect(text, '[es] Barbecue pork rice');
    });

    test('sentences still go to Google', () async {
      final (_, asked) = await translate(
        '今天休息',
        Language.mandarin,
        Language.english,
      );
      expect(asked, ['今天休息']);
    });

    test('dishes in a sentence go to Google in English', () async {
      final (text, asked) = await translate(
        '我想點一個叉燒飯',
        Language.cantonese,
        Language.english,
      );
      expect(asked, ['我想要一个barbecue pork rice']);
      expect(text, '[en] 我想要一个barbecue pork rice');
    });

    test('Mandarin and Cantonese keep the Chinese name', () async {
      final (text, asked) = await translate(
        '叉烧饭',
        Language.mandarin,
        Language.cantonese,
      );
      expect(text, '叉燒飯');
      expect(asked, isEmpty);
    });
  });
}
