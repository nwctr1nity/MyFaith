import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/content/quran.dart';
import '../../core/content/word_quiz.dart';
import '../../l10n/app_localizations.dart';
import '../../state/app_settings.dart';
import '../../state/content_providers.dart';
import '../theme.dart';
import 'words_quiz_screen.dart';

/// The ayah translation trainer: the overall count, three levels and the
/// way in by surah.
class WordsScreen extends ConsumerWidget {
  const WordsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final language = Localizations.localeOf(context).languageCode;
    final book = ref.watch(wordBookProvider(wordBookLanguage(language)));

    return Scaffold(
      appBar: AppBar(title: Text(l.wbwTitle)),
      body: book.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (book) => _Body(book: book),
      ),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.book});

  final WordBook book;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final progress = ref.watch(
      settingsProvider.select((s) => s.wordProgress(book.ayahCount)),
    );
    final all = book.playable().toList();
    final done = progress.countIn(all);

    void open(Widget screen) =>
        Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => screen));

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        Container(
          decoration: BoxDecoration(
            gradient: heroGradient(theme.colorScheme),
            borderRadius: BorderRadius.circular(24),
          ),
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l.wbwHint,
                style: theme.textTheme.bodyMedium?.copyWith(color: onHeroMuted),
              ),
              const SizedBox(height: 6),
              Text(
                l.wbwProgress(done, all.length),
                style: theme.textTheme.titleLarge?.copyWith(color: onHero),
              ),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: all.isEmpty ? 0 : done / all.length,
                  minHeight: 8,
                  color: onHero,
                  backgroundColor: onHero.withValues(alpha: 0.22),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        for (final level in WordLevel.values) ...[
          _LevelCard(
            level: level,
            book: book,
            progress: progress,
            onTap: () => open(WordsQuizScreen(level: level)),
          ),
          const SizedBox(height: 10),
        ],
        _Tile(
          icon: Icons.menu_book_outlined,
          title: l.wbwBySurah,
          subtitle: l.wbwBySurahHint,
          onTap: () => open(const WordsSurahPicker()),
        ),
      ],
    );
  }
}

class _LevelCard extends StatelessWidget {
  const _LevelCard({
    required this.level,
    required this.book,
    required this.progress,
    required this.onTap,
  });

  final WordLevel level;
  final WordBook book;
  final WordProgress progress;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final ayahs = book.playable(level: level).toList();
    final done = progress.countIn(ayahs);
    final (title, hint, icon) = switch (level) {
      WordLevel.easy => (
        l.wbwEasy,
        l.wbwEasyHint,
        Icons.signal_cellular_alt_1_bar,
      ),
      WordLevel.medium => (
        l.wbwMedium,
        l.wbwMediumHint,
        Icons.signal_cellular_alt_2_bar,
      ),
      WordLevel.hard => (l.wbwHard, l.wbwHardHint, Icons.signal_cellular_alt),
    };
    return _Tile(
      icon: icon,
      title: title,
      subtitle: hint,
      count: l.wbwCount(done, ayahs.length),
      value: ayahs.isEmpty ? 0 : done / ayahs.length,
      onTap: onTap,
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.count,
    this.value,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? count;
  final double? value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 12, 16),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: scheme.onPrimaryContainer),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                        if (count != null)
                          Text(
                            count!,
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: scheme.primary,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    if (value != null) ...[
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          value: value,
                          minHeight: 5,
                          backgroundColor: scheme.surfaceContainerHighest,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Directionality.of(context) == TextDirection.rtl
                    ? Icons.chevron_left
                    : Icons.chevron_right,
                color: scheme.outline,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The list of surahs with what is translated in each. A tap opens the
/// surah in the trainer, or, with [returnPick], hands the number back.
class WordsSurahPicker extends ConsumerWidget {
  const WordsSurahPicker({super.key, this.returnPick = false});

  final bool returnPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final language = Localizations.localeOf(context).languageCode;
    final surahs = ref.watch(surahIndexProvider).value;
    final book = ref.watch(wordBookProvider(wordBookLanguage(language))).value;

    return Scaffold(
      appBar: AppBar(title: Text(l.wbwBySurah)),
      body: surahs == null || book == null
          ? const Center(child: CircularProgressIndicator())
          : Consumer(
              builder: (context, ref, _) {
                final progress = ref.watch(
                  settingsProvider.select(
                    (s) => s.wordProgress(book.ayahCount),
                  ),
                );
                return ListView.separated(
                  padding: const EdgeInsets.only(bottom: 24),
                  itemCount: surahs.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final SurahInfo s = surahs[i];
                    final ayahs = book.playable(surah: s.number).toList();
                    final done = progress.countIn(ayahs);
                    final complete = ayahs.isNotEmpty && done == ayahs.length;
                    final name = s.localizedName(language);
                    final meaning = s.localizedMeaning(language);
                    final sameAsName =
                        foldForSearch(meaning) == foldForSearch(name);
                    return ListTile(
                      leading: CircleAvatar(
                        radius: 18,
                        backgroundColor: complete
                            ? scheme.primary
                            : scheme.surfaceContainerHigh,
                        child: complete
                            ? Icon(
                                Icons.check,
                                size: 18,
                                color: scheme.onPrimary,
                              )
                            : Text(
                                '${s.number}',
                                style: theme.textTheme.labelLarge,
                              ),
                      ),
                      title: Text(name),
                      subtitle: meaning.isEmpty || sameAsName
                          ? null
                          : Text(meaning),
                      trailing: Text(
                        l.wbwCount(done, ayahs.length),
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: done > 0
                              ? scheme.primary
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                      onTap: () {
                        if (returnPick) {
                          Navigator.of(context).pop(s.number);
                        } else {
                          Navigator.of(context).pushReplacement(
                            MaterialPageRoute<void>(
                              builder: (_) => WordsQuizScreen(surah: s.number),
                            ),
                          );
                        }
                      },
                    );
                  },
                );
              },
            ),
    );
  }
}
