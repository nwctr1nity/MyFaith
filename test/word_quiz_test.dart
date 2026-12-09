import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:muslim_app/core/content/word_quiz.dart';

void main() {
  WordRound round(List<String> glosses) =>
      WordRound([for (final g in glosses) WordSlot(1, g)], math.Random(1));

  int chipOf(WordRound r, String text, {int skip = 0}) {
    var seen = 0;
    for (var c = 0; c < r.chips.length; c++) {
      if (r.chips[c] == text && !r.isUsed(c) && seen++ == skip) return c;
    }
    throw StateError('no chip $text');
  }

  test('a placed word moves the selection to the next empty box', () {
    final r = round(['a', 'b', 'c', 'd']);
    expect(r.selected, 0);
    r.place(chipOf(r, 'a'));
    expect(r.textAt(0), 'a');
    expect(r.selected, 1);
    r.select(3);
    r.place(chipOf(r, 'd'));
    expect(r.selected, 1, reason: 'wraps around to the first empty box');
    r.place(chipOf(r, 'b'));
    r.place(chipOf(r, 'c'));
    expect(r.full, isTrue);
  });

  test('erase empties only the selected box and keeps the selection', () {
    final r = round(['a', 'b', 'c']);
    r.place(chipOf(r, 'a'));
    r.place(chipOf(r, 'b'));
    r.select(0);
    r.erase();
    expect(r.textAt(0), isNull);
    expect(r.textAt(1), 'b');
    expect(r.selected, 0);
    expect(r.isUsed(chipOf(r, 'a')), isFalse);
  });

  test('a used word moves from its box into the selected one', () {
    final r = round(['a', 'b']);
    final a = chipOf(r, 'a');
    r.place(a);
    expect(r.selected, 1);
    r.place(a);
    expect(r.textAt(0), isNull);
    expect(r.textAt(1), 'a');
  });

  test(
    'check marks right and wrong boxes; equal meanings are interchangeable',
    () {
      final r = round(['Аллах', 'x', 'Аллах']);
      r.place(chipOf(r, 'Аллах', skip: 1));
      r.place(chipOf(r, 'Аллах'));
      r.place(chipOf(r, 'x'));
      expect(r.check(), isFalse);
      expect(r.marks, [true, false, false]);
      expect(r.selected, 1, reason: 'the first wrong box is selected');
      r.erase();
      expect(r.marks[1], isNull, reason: 'a changed box loses its mark');
      r.select(2);
      r.erase();
      r.select(1);
      r.place(chipOf(r, 'x'));
      r.place(chipOf(r, 'Аллах'));
      expect(r.check(), isTrue);
      expect(r.solved, isTrue);
    },
  );

  test('progress bits survive encoding', () {
    final p = WordProgress.decode(null, 6236);
    expect(p.has(6235), isFalse);
    final q = WordProgress.decode(p.encodeWith(6235), 6236);
    expect(q.has(6235), isTrue);
    expect(q.count, 1);
    expect(WordProgress.decode('not base64!', 6236).count, 0);
  });

  test('the bundled word data covers every ayah but the disjoined letters', () {
    for (final lang in ['ru', 'en']) {
      final book = WordBook.fromJson(
        jsonDecode(File('assets/quran/wbw/$lang.json').readAsStringSync()),
      );
      expect(book.surahs.length, 114);
      expect(book.ayahCount, 6236);
      expect(book.playable().length, 6216);
      expect(book.slots(2, 1), isNull);
      expect(book.slots(1, 1)!.length, 4);
      expect(book.refOf(book.indexOf(114, 6)), (114, 6));
      expect(book.refOf(book.indexOf(2, 1)), (2, 1));
      final levels = {
        for (final l in WordLevel.values) l: book.playable(level: l).length,
      };
      expect(levels.values.fold(0, (a, b) => a + b), 6216);
      expect(levels.values.every((n) => n > 1500), isTrue);
    }
  });

  test('each slot gets its Arabic words', () {
    final text = 'وَمَا كَانَ ٱللَّهُ لِيُعۡجِزَهُۥ';
    expect(
      arabicForSlots(text, const [
        WordSlot(2, 'x'),
        WordSlot(1, 'y'),
        WordSlot(1, 'z'),
      ]),
      ['وَمَا كَانَ', 'ٱللَّهُ', 'لِيُعۡجِزَهُۥ'],
    );
  });
}
