import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:conversion_cat/data/translator.dart';
import 'package:conversion_cat/logic/cantonese.dart';
import 'package:conversion_cat/logic/language.dart';
import 'package:conversion_cat/logic/mou.dart';
import 'package:conversion_cat/logic/photo_text.dart';
import 'package:flutter_test/flutter_test.dart';

import 'translate_test.dart' show FakeEngine;

final characters = File('assets/chinese/characters.txt').readAsStringSync();
final words = File('assets/chinese/cantonese.txt').readAsStringSync();
final ordinary = File('assets/chinese/ordinary.txt').readAsStringSync();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final cantonese = Cantonese(characters, words, ordinary);

  group('Cantonese to Mandarin', () {
    for (final (from, to) in const [
      // Getting around
      ('廁所喺邊度呀？', '厕所在哪里啊？'),
      ('呢個幾多錢？平啲得唔得？', '这个多少钱？便宜点行不行？'),
      ('前面路口轉左', '前面路口左转'),
      ('唔好意思，我唔識講廣東話', '不好意思，我不懂粤语'),
      ('我唔知。', '我不知道。'),
      ('如果我知道你病咗', '如果我知道你病了'),
      // Signs and menus
      ('今日冇魚賣', '今天没有鱼卖'),
      ('我哋搬咗去隔籬街', '我们搬了去隔壁街'),
      ('有咩想問搵我哋', '有什么想问找我们'),
      ('凍檸茶', '冰柠檬茶'),
      ('雲吞麵', '馄饨面'),
      // More than swapping words
      ('個老師好靚', '那个老师很漂亮'),
      ('你個花樽', '你的花瓶'),
      ('佢高過我', '他比我高'),
      ('俾杯水我', '给我杯水'),
      ('早餐準備好未呀？', '早餐准备好了吗？'),
      ('佢哋俾我走', '他们让我走'),
      ('我哋未食飯', '我们还没吃饭'),
      ('未必係真', '未必是真'),
      ('佢講英文好似美國人咁流利', '他说英语像美国人一样流利'),
      ('但係個細路好開心', '但是那个小孩很高兴'),
      ('你喺學校度讀書', '你在学校读书'),
      ('你點呀？', '你怎么样？'),
      ('我對花生敏感', '我对花生过敏'),
      ('我點處理呢件事？', '我怎么处理这件事？'),
      ('我點菜喇', '我点菜了'),
      ('機場點去？', '机场怎么去？'),
      ('十二點去食飯', '十二点去吃饭'),
      ('你係唔係老師嚟㗎？', '你是不是老师？'),
      ('今日冇冷氣', '今天没有空调'),
      // Ordinary words with a character that changes by itself.
      ('系統好慢，我好緊張', '系统很慢，我很紧张'),
      ('電視台嘅設計影響好大', '电视台的设计影响很大'),
      ('張枱上面有本書', '张桌子上面有本书'),
      ('個人資料', '个人资料'),
      // Worded so that Google gets them right.
      ('唔該排隊', '请排队'),
      ('唔該，廁所喺邊？', '你好，厕所在哪里？'),
      ('一杯凍檸茶，唔該！', '一杯冰柠檬茶，谢谢！'),
      ('唔該晒！', '谢谢！'),
      ('呢度唔准食煙', '这里禁止吸烟'),
      ('可唔可以幫我影張相呀？', '可以帮我拍照吗？'),
      ('你識唔識講英文？', '你懂不懂英语？'),
      ('我唔識講廣東話', '我不懂粤语'),
      ('嗰套電影過咗一半', '那套电影过了一半'),
      ('我三點到五點喺屋企', '我三点到五点在家'),
      ('你認真㗎？', '你认真的吗？'),
      ('你隻錶準唔準㗎？', '你的表准不准？'),
      // Words that only look like the ones to swap
      ('食物同飲品', '食物和饮品'),
      ('我同學喺銀行', '我同学在银行'),
      ('我覺得意大利好靚', '我觉得意大利很漂亮'),
      ('呢間公司', '这间公司'),
      // Typed in simplified characters, or without the Cantonese ones
      ('我唔知边度有巴士', '我不知道哪里有公交车'),
      ('嗰D唔系我既鞋', '那些不是我的鞋'),
    ]) {
      test(from, () => expect(cantonese.toMandarin(from), to));
    }
  });

  group('Mandarin to Cantonese', () {
    for (final (from, to) in const [
      ('厕所在哪里？', '廁所喺邊度？'),
      ('这个多少钱？', '呢個幾多錢？'),
      ('我不知道', '我唔知'),
      ('他们昨天没有来', '佢哋尋日冇嚟'),
      ('你想吃什么？', '你想食乜嘢？'),
      ('现在几点？', '而家幾點？'),
      ('谢谢你', '多謝你'),
      // 发, 后, 里, 面 and 干 each stand for several traditional characters.
      ('头发', '頭髮'),
      ('发现', '發現'),
      ('以后', '以後'),
      ('皇后', '皇后'),
      ('干净', '乾淨'),
      ('面包', '麵包'),
      ('天津的天气', '天津嘅天氣'),
      ('冷气开放', '冷氣開放'),
      ('水电站', '水電站'),
      ('我家不怕冷', '我屋企唔驚凍'),
      ('我对花生过敏', '我對花生敏感'),
      ('温度', '溫度'),
      ('请阅读说明', '請閱讀說明'),
      ('早餐准备好了吗？', '早餐準備好未？'),
      ('太贵了，便宜一点可以吗？', '太貴喇，平啲可以嗎？'),
      ('我走了', '我走咗'),
      ('我累了', '我攰喇'),
    ]) {
      test(from, () => expect(cantonese.toCantonese(from), to));
    }
  });

  test('traditional Mandarin only changes characters', () {
    expect(cantonese.toSimplified('請勿飲食，謝謝合作'), '请勿饮食，谢谢合作');
    expect(cantonese.toSimplified('Wi-Fi 免費 24 小時'), 'Wi-Fi 免费 24 小时');
  });

  test('every word pair is complete, and in the right characters', () {
    for (final line in words.split('\n')) {
      if (line.isEmpty || '#['.contains(line[0])) continue;
      for (final pair in line.split(' ')) {
        final sides = pair.split('=');
        expect(sides.length, 2, reason: pair);
        expect(sides.every((s) => s.isNotEmpty), true, reason: pair);
      }
    }
    // What goes to Google has to be simplified.
    final toMandarin = words.split('[Mandarin').first;
    for (final m in RegExp(r'=(\S+)').allMatches(toMandarin)) {
      expect(cantonese.toSimplified(m[1]!), m[1], reason: m[0]);
    }
  });

  test('ordinary words stay as they are', () {
    for (final line in ordinary.trim().split('\n')) {
      for (final word in line.split(' ').skip(1)) {
        line.startsWith('m')
            ? expect(cantonese.toMandarin(word), word)
            : expect(cantonese.toSimplified(cantonese.toCantonese(word)), word);
      }
    }
  });

  test('no word is in a list twice', () {
    final listed = words.replaceAll(RegExp('^#.*', multiLine: true), '');
    for (final list in listed.split('[Mandarin')) {
      final seen = <String>{};
      for (final m in RegExp(r'(?<=^|\s)([^\s=#]+)=').allMatches(list)) {
        expect(seen.add(m[1]!), true, reason: m[1]);
      }
    }
  });

  test('tells Cantonese from Mandarin', () {
    for (final s in ['唔該排隊', '凍檸茶 \$22', '乾炒牛河', '呢度唔准食煙', '嗰D嘢']) {
      expect(looksCantonese(s), true, reason: s);
    }
    for (final s in ['请勿吸烟', '請勿飲食', '宫保鸡丁 38元', '臺北車站', '勇敢的士兵', '呢']) {
      expect(looksCantonese(s), false, reason: s);
    }
  });

  test('tells 冇 from 有 by looking at the picture', () async {
    // "No fish today" and "Any questions, ask us". Google's reader saw 有 in
    // both.
    final photo = PhotoText.fromJson(
      jsonDecode(File('test/photos/mou.json').readAsStringSync()),
    );
    final codec = await ui.instantiateImageCodec(
      File('test/photos/mou.jpg').readAsBytesSync(),
    );
    final pixels = await (await codec.getNextFrame()).image.toByteData();
    expect(
      [for (final l in fixMou(photo, pixels!, photo.size).lines) l.text],
      ['今日冇魚賣', '有咩想間搵我哋'],
    );
    // Nothing to see in a blank picture.
    final blank = ByteData(pixels.lengthInBytes);
    expect(
      [for (final l in fixMou(photo, blank, photo.size).lines) l.text],
      ['今日有魚賣', '有咩想間搵我哋'],
    );
  });

  group('the translator', () {
    late FakeEngine engine;
    late Translator translator;
    setUp(() async {
      engine = FakeEngine({Language.mandarin});
      translator = Translator(engine);
      await translator.check();
    });

    test('shares one download between Mandarin and Cantonese', () async {
      expect(translator.pack(Language.cantonese), Pack.ready);
      await translator.delete(Language.mandarin);
      expect(translator.pack(Language.cantonese), Pack.missing);
      expect(translator.needed(Language.cantonese, Language.spanish), [
        Language.mandarin,
        Language.spanish,
      ]);
      expect(Language.packs.length, Language.values.length - 1);
    });

    test('hands Google Mandarin, and turns its Mandarin around', () async {
      expect(
        await translator.translate(
          '呢個幾多錢？',
          Language.cantonese,
          Language.english,
        ),
        '[en] 这个多少钱？',
      );
      // Taiwan and Hong Kong write Mandarin in traditional characters.
      expect(
        await translator.translate('謝謝', Language.mandarin, Language.english),
        '[en] 谢谢',
      );
      expect(
        await translator.translate('不知道', Language.english, Language.cantonese),
        '[zh] 唔知',
      );
    });

    test('goes between the two without Google', () async {
      await translator.delete(Language.mandarin);
      expect(translator.needed(Language.mandarin, Language.cantonese), isEmpty);
      engine.asked.clear();
      expect(
        await translator.translate(
          '我不知道\n\n谢谢',
          Language.mandarin,
          Language.cantonese,
        ),
        '我唔知\n\n多謝',
      );
      expect(
        await translator.translate(
          '我唔知',
          Language.cantonese,
          Language.mandarin,
        ),
        '我不知道',
      );
      expect(engine.asked, isEmpty);
    });
  });
}
