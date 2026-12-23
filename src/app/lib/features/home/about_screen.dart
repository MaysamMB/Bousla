import 'package:bousla_engine/bousla_engine.dart' show Language, LocalizedText;
import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../shared/language.dart';
import '../../shared/open_link.dart' as shared;
import '../../shared/widgets/bousla_mark.dart';
import '../../shared/widgets/language_switcher.dart';

/// One person on the team, with their public LinkedIn page.
class TeamMember {
  const TeamMember({
    required this.name,
    required this.major,
    required this.linkedIn,
    this.photo,
  });

  final LocalizedText name;

  /// Their study programme at Hebron University (College of IT).
  final LocalizedText major;
  final String linkedIn;

  /// A bundled photo (asset path), shared by its owner; initials otherwise.
  final String? photo;

  /// The first letter of each part of the name, for the round badge.
  String initials(Language lang) => name
      .of(lang)
      .split(' ')
      .where((p) => p.isNotEmpty)
      .take(2)
      .map((p) => p.characters.first)
      .join();
}

const _computerScience = LocalizedText(
  ar: 'علم الحاسوب',
  en: 'Computer Science',
);

// Hebron University's name for it: "Major Computer Science / Minor Data
// Science & Artificial Intelligence".
const _dataScienceAi = LocalizedText(
  ar: 'علم الحاسوب / فرعي علم البيانات والذكاء الاصطناعي',
  en: 'Computer Science / Minor in Data Science & AI',
);

/// The team that built Bousla (Educathon 2026, Hebron University).
const bouslaTeam = [
  TeamMember(
    name: LocalizedText(ar: 'ميسم برادعيه', en: 'Maysam Baradiya'),
    major: _computerScience,
    linkedIn: 'https://www.linkedin.com/in/maysam-baradiya-589757347/',
    photo: 'assets/team/maysam.jpg',
  ),
  TeamMember(
    name: LocalizedText(ar: 'ياسمين النتشة', en: 'Yasmeen Alnatsheh'),
    major: _dataScienceAi,
    linkedIn: 'https://www.linkedin.com/in/yasmeen-alnatsheh-4484a73a3/',
  ),
  TeamMember(
    name: LocalizedText(ar: 'لينا دغاغمة', en: 'Leena Aldaghaghma'),
    major: _dataScienceAi,
    linkedIn:
        'https://www.linkedin.com/in/leena-hammouda-awad-aldaghaghma-193667399/',
  ),
  TeamMember(
    name: LocalizedText(ar: 'سهى التميمي', en: 'Suha Altamimi'),
    major: _dataScienceAi,
    linkedIn: 'https://www.linkedin.com/in/suha-altamimi-800a93405/',
  ),
];

/// What Bousla is, how it uses AI, and who made it.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key, this.openLink = shared.openLink});

  /// Opens a LinkedIn page (replaced in tests).
  final void Function(String url) openLink;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final lang = currentLanguage(context);

    Widget section(String title) => Padding(
          padding: const EdgeInsets.only(top: 32, bottom: 12),
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: theme.textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
          ),
        );

    final features = [
      (
        Icons.auto_awesome_outlined,
        l.aboutFeatureQuestionsTitle,
        l.aboutFeatureQuestionsBody
      ),
      (Icons.qr_code_2, l.aboutFeatureJoinTitle, l.aboutFeatureJoinBody),
      (
        Icons.insights_outlined,
        l.aboutFeatureMasteryTitle,
        l.aboutFeatureMasteryBody
      ),
      (
        Icons.account_tree_outlined,
        l.aboutFeatureMapTitle,
        l.aboutFeatureMapBody
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(l.aboutTitle),
        actions: const [LanguageSwitcher()],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
            children: [
              // Hero.
              Container(
                padding:
                    const EdgeInsets.symmetric(vertical: 32, horizontal: 24),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(28),
                  gradient: LinearGradient(
                    begin: AlignmentDirectional.topStart,
                    end: AlignmentDirectional.bottomEnd,
                    colors: [
                      colors.primary.withValues(alpha: 0.22),
                      colors.surfaceContainerHigh,
                    ],
                  ),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Column(
                  children: [
                    const BouslaMark(size: 72),
                    const SizedBox(height: 16),
                    Text(
                      l.appTitle,
                      style: theme.textTheme.headlineMedium
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l.aboutIntro,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyLarge?.copyWith(height: 1.6),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // The award.
              Container(
                key: const ValueKey('about-award'),
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  color: colors.tertiary.withValues(alpha: 0.14),
                  border: Border.all(
                    color: colors.tertiary.withValues(alpha: 0.6),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: colors.tertiary,
                      ),
                      child: Icon(
                        Icons.emoji_events,
                        size: 32,
                        color: colors.onTertiary,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l.aboutAwardTitle,
                            style: theme.textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 4),
                          Text(l.aboutAwardBody,
                              style: theme.textTheme.bodyMedium),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              section(l.aboutWhatTitle),
              LayoutBuilder(
                builder: (context, c) {
                  final columns = c.maxWidth >= 560 ? 2 : 1;
                  final width = (c.maxWidth - 12 * (columns - 1)) / columns;
                  return Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (final (icon, title, body) in features)
                        SizedBox(
                          width: width,
                          child: _FeatureCard(
                            icon: icon,
                            title: title,
                            body: body,
                          ),
                        ),
                    ],
                  );
                },
              ),

              section(l.aboutPrinciplesTitle),
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    children: [
                      for (final (icon, text) in [
                        (Icons.fact_check_outlined, l.aboutPrincipleReview),
                        (Icons.balance_outlined, l.aboutPrincipleUncertainty),
                        (Icons.lock_outline, l.aboutPrinciplePrivacy),
                        (Icons.translate, l.aboutPrincipleLanguages),
                      ])
                        ListTile(
                          leading: Icon(icon, color: colors.primary),
                          title: Text(text),
                        ),
                    ],
                  ),
                ),
              ),

              section(l.aboutTeamTitle),
              Text(l.aboutTeamBody, style: theme.textTheme.bodyMedium),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, c) {
                  final columns = c.maxWidth >= 560 ? 2 : 1;
                  final width = (c.maxWidth - 12 * (columns - 1)) / columns;
                  return Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (final (i, m) in bouslaTeam.indexed)
                        SizedBox(
                          width: width,
                          child: _MemberCard(
                            member: m,
                            lang: lang,
                            index: i,
                            linkLabel: l.aboutLinkedIn,
                            onOpen: () => openLink(m.linkedIn),
                          ),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 32),
              Text(
                l.aboutFooter,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: colors.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FeatureCard extends StatelessWidget {
  const _FeatureCard({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                color: colors.primary.withValues(alpha: 0.14),
              ),
              child: Icon(icon, color: colors.primary),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(body,
                style: theme.textTheme.bodyMedium?.copyWith(height: 1.5)),
          ],
        ),
      ),
    );
  }
}

class _MemberCard extends StatelessWidget {
  const _MemberCard({
    required this.member,
    required this.lang,
    required this.index,
    required this.linkLabel,
    required this.onOpen,
  });

  final TeamMember member;
  final Language lang;
  final int index;
  final String linkLabel;
  final VoidCallback onOpen;

  // LinkedIn's blue, for its own button only.
  static const _linkedInBlue = Color(0xFF0A66C2);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final other = lang == Language.ar ? Language.en : Language.ar;
    final accents = [colors.primary, colors.tertiary];
    final accent = accents[index % accents.length];
    return Card(
      key: ValueKey('member-$index'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 64,
              height: 64,
              alignment: Alignment.center,
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [accent, accent.withValues(alpha: 0.55)],
                ),
              ),
              child: member.photo != null
                  ? ClipOval(
                      child: Image.asset(
                        member.photo!,
                        key: ValueKey('photo-$index'),
                        width: 59,
                        height: 59,
                        fit: BoxFit.cover,
                        semanticLabel: member.name.of(lang),
                      ),
                    )
                  : Text(
                      member.initials(lang),
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: colors.surface,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    member.name.of(lang),
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    member.name.of(other),
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: colors.onSurfaceVariant),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.school_outlined, size: 16, color: accent),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          member.major.of(lang),
                          key: ValueKey('major-$index'),
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Semantics(
                    link: true,
                    child: OutlinedButton.icon(
                      key: ValueKey('linkedin-$index'),
                      onPressed: onOpen,
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        side: const BorderSide(color: _linkedInBlue),
                      ),
                      icon: Container(
                        width: 18,
                        height: 18,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _linkedInBlue,
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: const Text(
                          'in',
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            height: 1,
                          ),
                        ),
                      ),
                      label: Text(linkLabel),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
