import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/content/quran.dart';
import '../../core/content/word_quiz.dart';
import '../../l10n/app_localizations.dart';
import '../../state/app_settings.dart';
import '../../state/content_providers.dart';
import '../theme.dart';
import 'words_screen.dart';

/// Matching the words of one ayah with their meanings. With [level] the
/// ayahs come at random from that level, skipping the ones already done;
/// with [surah] they go in order from the first ayah to the last.
class WordsQuizScreen extends ConsumerStatefulWidget {
  const WordsQuizScreen({super.key, this.level, this.surah})
    : assert((level == null) != (surah == null));

  final WordLevel? level;
  final int? surah;

  @override
  ConsumerState<WordsQuizScreen> createState() => _WordsQuizScreenState();
}

class _WordsQuizScreenState extends ConsumerState<WordsQuizScreen> {
  final _random = math.Random();
  final _scroll = ScrollController();

  /// The ayah on screen, by index among all 6236; null before the first
  /// pick, -1 when a level has nothing left.
  int? _index;
  int? _surah;
  WordRound? _round;

  @override
  void initState() {
    super.initState();
    _surah = widget.surah;
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  WordProgress _progress(WordBook book) =>
      ref.read(settingsProvider).wordProgress(book.ayahCount);

  void _show(WordBook book, int index) {
    final (s, a) = book.refOf(index);
    final slots = book.slots(s, a);
    _index = index;
    _round = slots == null ? null : WordRound(slots, _random);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _pickRandom(WordBook book) {
    final progress = _progress(book);
    final left = [
      for (final i in book.playable(level: widget.level))
        if (!progress.has(i) && i != _index) i,
    ];
    if (left.isEmpty) {
      // The one on screen may be the last left.
      if (_index != null && _index! >= 0 && !progress.has(_index!)) {
        _show(book, _index!);
      } else {
        _index = -1;
        _round = null;
      }
      return;
    }
    _show(book, left[_random.nextInt(left.length)]);
  }

  void _startSurah(WordBook book, int surah) {
    final progress = _progress(book);
    // A fresh or finished surah starts from its first ayah, the letters
    // included; one begun goes on from the first ayah not done.
    final first = book.indexOf(surah, 1);
    final ayahs = book.playable(surah: surah).toList();
    final open = ayahs.where((i) => !progress.has(i));
    final begun = open.length < ayahs.length;
    _surah = surah;
    _show(book, begun && open.isNotEmpty ? open.first : first);
  }

  void _next(WordBook book) {
    setState(() {
      if (widget.level != null) {
        _pickRandom(book);
        return;
      }
      final (s, a) = book.refOf(_index!);
      if (a < book.surahs[s - 1].length) _show(book, _index! + 1);
    });
  }

  Future<void> _changeSurah(WordBook book) async {
    final picked = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => const WordsSurahPicker(returnPick: true),
      ),
    );
    if (picked != null && mounted) setState(() => _startSurah(book, picked));
  }

  void _check(WordBook book) {
    final round = _round!;
    setState(round.check);
    if (round.solved && !_progress(book).has(_index!)) {
      ref
          .read(settingsProvider.notifier)
          .markAyahMatched(_index!, book.ayahCount);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final language = Localizations.localeOf(context).languageCode;
    final bookValue = ref.watch(wordBookProvider(wordBookLanguage(language)));
    final book = bookValue.value;
    final surahs = ref.watch(surahIndexProvider).value;

    if (book != null && _index == null) {
      if (widget.level != null) {
        _pickRandom(book);
      } else {
        _startSurah(book, _surah!);
      }
    }

    final title = widget.level == null
        ? l.wbwTitle
        : switch (widget.level!) {
            WordLevel.easy => l.wbwEasy,
            WordLevel.medium => l.wbwMedium,
            WordLevel.hard => l.wbwHard,
          };

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          if (book != null && widget.level != null && (_index ?? -1) >= 0)
            IconButton(
              tooltip: l.wbwSkip,
              icon: const Icon(Icons.shuffle),
              onPressed: () => setState(() => _pickRandom(book)),
            ),
          if (book != null && widget.surah != null)
            TextButton.icon(
              icon: const Icon(Icons.swap_horiz),
              label: Text(l.wbwChangeSurah),
              onPressed: () => _changeSurah(book),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: book == null || surahs == null
          ? const Center(child: CircularProgressIndicator())
          : _index == -1
          ? _LevelDone()
          : _Ayah(
              key: ValueKey(_index),
              book: book,
              info: surahs[book.refOf(_index!).$1 - 1],
              index: _index!,
              round: _round,
              surahMode: widget.surah != null,
              scroll: _scroll,
              onChanged: () => setState(() {}),
              onCheck: () => _check(book),
              onNext: () => _next(book),
              onChangeSurah: () => _changeSurah(book),
            ),
    );
  }
}

class _LevelDone extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.emoji_events_outlined,
              size: 56,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 16),
            Text(
              l.wbwLevelDone,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              l.wbwLevelDoneHint,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Colours for a box marked right; the theme has no green of its own.
(Color, Color) _rightColors(Brightness brightness) =>
    brightness == Brightness.dark
    ? (const Color(0xFF1E4D2B), const Color(0xFFB7F0C4))
    : (const Color(0xFFD3F5DB), const Color(0xFF0F5223));

const _green = Color(0xFF1F8A3B);

class _Ayah extends ConsumerWidget {
  const _Ayah({
    super.key,
    required this.book,
    required this.info,
    required this.index,
    required this.round,
    required this.surahMode,
    required this.scroll,
    required this.onChanged,
    required this.onCheck,
    required this.onNext,
    required this.onChangeSurah,
  });

  final WordBook book;
  final SurahInfo info;
  final int index;
  final WordRound? round;
  final bool surahMode;
  final ScrollController scroll;
  final VoidCallback onChanged;
  final VoidCallback onCheck;
  final VoidCallback onNext;
  final VoidCallback onChangeSurah;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final language = Localizations.localeOf(context).languageCode;
    final (surah, ayah) = book.refOf(index);
    final text = ref.watch(surahTextProvider(surah)).value;
    final progress = ref.watch(
      settingsProvider.select((s) => s.wordProgress(book.ayahCount)),
    );
    final all = book.playable().toList();
    final done = progress.countIn(all);
    final total = all.length;
    final round = this.round;
    final last = ayah == info.ayahCount;

    if (text == null) return const Center(child: CircularProgressIndicator());
    final arabic = text.arabic[ayah - 1];
    final translation = language == 'ru'
        ? text.russian[ayah - 1]
        : text.english[ayah - 1];

    final right = round != null && round.solved;
    final wrong = round == null
        ? 0
        : round.marks.where((m) => m == false).length;

    return Column(
      children: [
        Expanded(
          child: ListView(
            controller: scroll,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${info.localizedName(language)} · '
                      '${l.wbwAyahOf(ayah, info.ayahCount)}',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: scheme.primary,
                      ),
                    ),
                  ),
                  Text(
                    l.wbwCount(done, total),
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: total == 0 ? 0 : done / total,
                  minHeight: 4,
                  backgroundColor: scheme.surfaceContainerHighest,
                ),
              ),
              const SizedBox(height: 14),
              Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 18),
                  child: round == null
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Text(
                            arabic,
                            textDirection: TextDirection.rtl,
                            textAlign: TextAlign.center,
                            style: quranTextStyle(40, scheme.onSurface),
                          ),
                        )
                      : _Boxes(
                          arabic: arabicForSlots(
                            arabic,
                            book.slots(surah, ayah)!,
                          ),
                          round: round,
                          onTap: (i) {
                            round.select(i);
                            onChanged();
                          },
                        ),
                ),
              ),
              const SizedBox(height: 14),
              if (round == null) ...[
                Text(
                  l.wbwLetters,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                _Translation(text: translation),
              ] else if (right) ...[
                _Status(
                  text: surahMode && last
                      ? '${l.wbwRight}. ${l.wbwSurahDone}'
                      : l.wbwRight,
                  good: true,
                ),
                const SizedBox(height: 12),
                _Translation(text: translation),
              ] else ...[
                if (wrong > 0) ...[
                  _Status(text: l.wbwWrong(wrong), good: false),
                  const SizedBox(height: 12),
                ] else ...[
                  Text(
                    l.wbwHow,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                _Chips(
                  round: round,
                  onTap: (c) {
                    round.place(c);
                    onChanged();
                  },
                ),
              ],
            ],
          ),
        ),
        _Buttons(
          round: round,
          surahMode: surahMode,
          last: last,
          onErase: () {
            round?.erase();
            onChanged();
          },
          onCheck: onCheck,
          onNext: surahMode && last ? onChangeSurah : onNext,
          lastLabel: surahMode && last ? l.wbwChangeSurah : null,
        ),
      ],
    );
  }
}

/// The ayah as words from right to left, each over its box.
class _Boxes extends StatelessWidget {
  const _Boxes({
    required this.arabic,
    required this.round,
    required this.onTap,
  });

  final List<String> arabic;
  final WordRound round;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (rightBg, rightFg) = _rightColors(theme.brightness);
    final scale = MediaQuery.textScalerOf(context);
    const arabicStyle = TextStyle(
      fontFamily: quranFont,
      fontSize: 30,
      height: 1.75,
    );
    final glossStyle = theme.textTheme.bodySmall?.copyWith(
      fontWeight: FontWeight.w500,
      height: 1.25,
    );
    double measure(String text, TextStyle? style) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: TextDirection.rtl,
        textScaler: scale,
      )..layout();
      final w = painter.width;
      painter.dispose();
      return w;
    }

    // Every box fits the longest single word of any meaning in this ayah,
    // so a meaning wraps between words, never inside one. Each tile is as
    // wide as that or its Arabic, whichever is wider: the ayah does not
    // reflow under the finger as the boxes fill.
    final minBox = math.min(
      220.0,
      math.max(
        84.0,
        [
              for (final a in round.answers)
                for (final w in a.split(' '))
                  if (w.isNotEmpty) measure(w, glossStyle),
            ].fold(0.0, math.max) +
            16,
      ),
    );
    double widthOf(String word) =>
        math.max(measure(word, arabicStyle) + 4, minBox);

    return Wrap(
      textDirection: TextDirection.rtl,
      alignment: WrapAlignment.start,
      spacing: 8,
      runSpacing: 10,
      children: [
        for (var i = 0; i < round.length; i++)
          Builder(
            builder: (context) {
              final text = round.textAt(i);
              final mark = round.marks[i];
              final selected = !round.solved && round.selected == i;
              final bg = mark == true
                  ? rightBg
                  : mark == false
                  ? scheme.errorContainer
                  : text != null
                  ? scheme.secondaryContainer
                  : scheme.surfaceContainerHighest;
              final fg = mark == true
                  ? rightFg
                  : mark == false
                  ? scheme.onErrorContainer
                  : scheme.onSecondaryContainer;
              return GestureDetector(
                onTap: () => onTap(i),
                behavior: HitTestBehavior.opaque,
                child: SizedBox(
                  width: widthOf(arabic[i]),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        arabic[i],
                        textDirection: TextDirection.rtl,
                        textAlign: TextAlign.center,
                        style: arabicStyle.copyWith(
                          color: selected ? scheme.primary : scheme.onSurface,
                        ),
                      ),
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        constraints: const BoxConstraints(minHeight: 44),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 6,
                        ),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: bg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: selected
                                ? scheme.primary
                                : mark == null && text == null
                                ? scheme.outlineVariant
                                : Colors.transparent,
                            width: selected ? 2 : 1,
                          ),
                        ),
                        child: Text(
                          text ?? '',
                          textAlign: TextAlign.center,
                          textDirection: Directionality.of(context),
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          style: glossStyle?.copyWith(color: fg),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

/// The meanings to pick from, shuffled. A used one stays in place, faint,
/// so the others do not jump; a tap moves it into the selected box.
class _Chips extends StatelessWidget {
  const _Chips({required this.round, required this.onTap});

  final WordRound round;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var c = 0; c < round.chips.length; c++)
          AnimatedOpacity(
            duration: const Duration(milliseconds: 150),
            opacity: round.isUsed(c) ? 0.38 : 1,
            child: Material(
              color: scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(14),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => onTap(c),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Text(
                    round.chips[c],
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: scheme.onSurface,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Status extends StatelessWidget {
  const _Status({required this.text, required this.good});

  final String text;
  final bool good;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (rightBg, rightFg) = _rightColors(theme.brightness);
    final bg = good ? rightBg : scheme.errorContainer;
    final fg = good ? rightFg : scheme.onErrorContainer;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(good ? Icons.check_circle : Icons.error_outline, color: fg),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodyMedium?.copyWith(color: fg),
            ),
          ),
        ],
      ),
    );
  }
}

class _Translation extends StatelessWidget {
  const _Translation({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l.wbwFullTranslation,
              style: theme.textTheme.labelLarge?.copyWith(
                color: scheme.primary,
              ),
            ),
            const SizedBox(height: 6),
            Text(text, style: theme.textTheme.bodyLarge?.copyWith(height: 1.5)),
          ],
        ),
      ),
    );
  }
}

class _Buttons extends StatelessWidget {
  const _Buttons({
    required this.round,
    required this.surahMode,
    required this.last,
    required this.onErase,
    required this.onCheck,
    required this.onNext,
    this.lastLabel,
  });

  final WordRound? round;
  final bool surahMode;
  final bool last;
  final VoidCallback onErase;
  final VoidCallback onCheck;
  final VoidCallback onNext;
  final String? lastLabel;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final round = this.round;
    final solved = round == null || round.solved;
    final nextStyle = FilledButton.styleFrom(
      backgroundColor: _green,
      foregroundColor: Colors.white,
      minimumSize: const Size.fromHeight(50),
    );
    return Material(
      color: scheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(
            children: [
              if (!solved) ...[
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 50),
                  ),
                  onPressed: round.textAt(round.selected) == null
                      ? null
                      : onErase,
                  icon: const Icon(Icons.backspace_outlined),
                  label: Text(l.wbwErase),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                    ),
                    onPressed: round.full ? onCheck : null,
                    child: Text(l.wbwCheck),
                  ),
                ),
                if (surahMode) ...[
                  const SizedBox(width: 10),
                  IconButton.filledTonal(
                    style: IconButton.styleFrom(
                      minimumSize: const Size(50, 50),
                    ),
                    tooltip: lastLabel ?? l.wbwNext,
                    onPressed: onNext,
                    icon: Icon(last ? Icons.swap_horiz : Icons.arrow_forward),
                  ),
                ],
              ] else
                Expanded(
                  child: FilledButton.icon(
                    style: nextStyle,
                    onPressed: onNext,
                    icon: Icon(
                      last && surahMode
                          ? Icons.swap_horiz
                          : Icons.arrow_forward,
                    ),
                    label: Text(lastLabel ?? l.wbwNext),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
