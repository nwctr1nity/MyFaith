import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

/// One box under the ayah: the meaning of [words] Arabic words in a row.
class WordSlot {
  const WordSlot(this.words, this.gloss);

  final int words;
  final String gloss;
}

/// Word-by-word meanings of the whole Quran in one language, built by
/// tool/build_wbw.py.
class WordBook {
  WordBook(this.surahs);

  /// Per surah, per ayah: the slots in reading order, or null for an ayah
  /// of the disjoined letters alone, which has nothing to match.
  final List<List<List<WordSlot>?>> surahs;

  static WordBook fromJson(Object? json) => WordBook([
    for (final surah in json as List)
      [
        for (final ayah in surah as List)
          ayah is List
              ? [
                  for (final s in ayah)
                    s is List
                        ? WordSlot(s[0] as int, s[1] as String)
                        : WordSlot(1, s as String),
                ]
              : null,
      ],
  ]);

  List<WordSlot>? slots(int surah, int ayah) => surahs[surah - 1][ayah - 1];

  /// Index of the first ayah of each surah among all 6236.
  late final List<int> _starts = () {
    final out = <int>[];
    var at = 0;
    for (final s in surahs) {
      out.add(at);
      at += s.length;
    }
    return out;
  }();

  int get ayahCount => _starts.last + surahs.last.length;

  int indexOf(int surah, int ayah) => _starts[surah - 1] + ayah - 1;

  (int, int) refOf(int index) {
    var s = _starts.length - 1;
    while (_starts[s] > index) {
      s--;
    }
    return (s + 1, index - _starts[s] + 1);
  }

  /// Ayahs that can be played, in order.
  Iterable<int> playable({WordLevel? level, int? surah}) sync* {
    for (var s = 0; s < surahs.length; s++) {
      if (surah != null && s != surah - 1) continue;
      for (var a = 0; a < surahs[s].length; a++) {
        final slots = surahs[s][a];
        if (slots == null) continue;
        if (level != null && WordLevel.of(slots.length) != level) continue;
        yield _starts[s] + a;
      }
    }
  }
}

/// Difficulty by the number of boxes in the ayah.
enum WordLevel {
  easy(1, 6),
  medium(7, 12),
  hard(13, 1 << 20);

  const WordLevel(this.min, this.max);

  final int min;
  final int max;

  static WordLevel of(int slots) => slots <= easy.max
      ? easy
      : slots <= medium.max
      ? medium
      : hard;
}

/// The Arabic text over each slot: the ayah split on spaces and grouped.
List<String> arabicForSlots(String ayah, List<WordSlot> slots) {
  final words = ayah.split(' ').where((w) => w.isNotEmpty).toList();
  final out = <String>[];
  var at = 0;
  for (final s in slots) {
    final end = math.min(at + s.words, words.length);
    out.add(words.sublist(math.min(at, end), end).join(' '));
    at = end;
  }
  return out;
}

/// Which ayahs were matched without a mistake left: one bit per ayah.
class WordProgress {
  WordProgress(this.bits);

  final Uint8List bits;

  static WordProgress decode(Object? value, int ayahCount) {
    final bits = Uint8List((ayahCount + 7) ~/ 8);
    if (value is String) {
      try {
        final raw = base64Decode(value);
        bits.setRange(0, math.min(raw.length, bits.length), raw);
      } on FormatException {
        // A damaged value counts as no progress.
      }
    }
    return WordProgress(bits);
  }

  bool has(int index) =>
      index ~/ 8 < bits.length && bits[index ~/ 8] & (1 << index % 8) != 0;

  String encodeWith(int index) {
    final next = Uint8List.fromList(bits);
    next[index ~/ 8] |= 1 << index % 8;
    return base64Encode(next);
  }

  /// Every ayah marked, whatever the level.
  int get count => bits.fold(0, (n, b) {
    var c = 0;
    for (var v = b; v != 0; v &= v - 1) {
      c++;
    }
    return n + c;
  });

  int countIn(Iterable<int> indexes) =>
      indexes.fold(0, (n, i) => has(i) ? n + 1 : n);
}

/// One ayah being matched: the boxes, the shuffled words below them, and
/// which box takes the next word.
class WordRound {
  WordRound(List<WordSlot> slots, math.Random random)
    : answers = [for (final s in slots) s.gloss],
      placed = List<int?>.filled(slots.length, null),
      marks = List<bool?>.filled(slots.length, null) {
    chips = [...answers]..shuffle(random);
  }

  final List<String> answers;
  late final List<String> chips;

  /// The chip in each box, by index into [chips].
  final List<int?> placed;

  /// After a check: true for a right box, false for a wrong one, until the
  /// box changes.
  final List<bool?> marks;

  int selected = 0;
  bool solved = false;

  int get length => answers.length;
  bool get full => !placed.contains(null);
  bool isUsed(int chip) => placed.contains(chip);
  String? textAt(int slot) =>
      placed[slot] == null ? null : chips[placed[slot]!];

  void select(int slot) {
    if (!solved) selected = slot;
  }

  /// Puts [chip] into the selected box, returning any chip it held to the
  /// list, and moves on to the next empty box. A chip already in another
  /// box moves from there.
  void place(int chip) {
    if (solved || placed[selected] == chip) return;
    final from = placed.indexOf(chip);
    if (from >= 0) {
      placed[from] = null;
      marks[from] = null;
    }
    placed[selected] = chip;
    marks[selected] = null;
    for (var step = 1; step <= length; step++) {
      final i = (selected + step) % length;
      if (placed[i] == null) {
        selected = i;
        return;
      }
    }
    if (selected < length - 1) selected++;
  }

  /// Empties the selected box; the selection stays.
  void erase() {
    if (solved) return;
    placed[selected] = null;
    marks[selected] = null;
  }

  /// Marks every box. Words with the same meaning count wherever they go.
  bool check() {
    for (var i = 0; i < length; i++) {
      marks[i] = textAt(i) == answers[i];
    }
    solved = !marks.contains(false);
    if (!solved) selected = marks.indexOf(false);
    return solved;
  }
}
