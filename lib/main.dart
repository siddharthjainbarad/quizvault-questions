import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'store.dart';
import 'theme/app_theme.dart';
import 'widgets/game_kit.dart';

const seed = Color(0xFFFF7043);
final store = Store();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await store.load();
  runApp(MaterialApp(
    title: 'Family Habits',
    debugShowCheckedModeBanner: false,
    theme: buildAppTheme(seed),
    home: const HomeScreen(),
  ));
}

Future<void> whatsapp(String phone, String text) => launchUrl(
      Uri.parse('https://wa.me/${phone.replaceAll(RegExp(r'[^0-9]'), '')}?text=${Uri.encodeComponent(text)}'),
      mode: LaunchMode.externalApplication,
    );

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: store, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final cs = Theme.of(context).colorScheme, t = Theme.of(context).textTheme;
    final mine = store.habitsFor(store.me);
    final doneCount = mine.where((h) => store.done(h, store.me)).length;
    final pct = mine.isEmpty ? 0.0 : doneCount / mine.length;
    final best = store.habits.fold(0, (b, h) => store.streak(h) > b ? store.streak(h) : b);
    final family = mine.where((h) => h.family).toList(), personal = mine.where((h) => !h.family).toList();
    final scores = store.weekScores().entries.toList()..sort((a, b) => b.value.compareTo(a.value));

    return Scaffold(
      appBar: AppBar(
        title: const Row(children: [Icon(Icons.local_fire_department_rounded), SizedBox(width: 8), Text('Family Habits')]),
        actions: [StatPill(icon: Icons.local_fire_department_rounded, value: '$best', color: seed), const SizedBox(width: 12)],
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
        SizedBox(
          height: 44,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final m in store.members)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: GameSurface(
                  radius: 16,
                  color: m.id == store.me ? seed : cs.surfaceContainerHigh,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  onTap: () => store.switchTo(m.id),
                  child: Text(m.name, style: TextStyle(fontWeight: FontWeight.w700, color: m.id == store.me ? onColor(seed) : cs.onSurface)),
                ),
              ),
            GameSurface(
              radius: 16,
              color: cs.surfaceContainerHigh,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              onTap: () => _addMember(context),
              child: const Icon(Icons.person_add_rounded, size: 20),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        GameSurface(
          radius: 20,
          color: Color.alphaBlend(seed.withValues(alpha: 0.10), cs.surfaceContainerHigh),
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              IconBadge(icon: Icons.emoji_events_rounded, tint: seed, size: 64, filled: true),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${store.member(store.me).name.toUpperCase()} · TODAY',
                      style: const TextStyle(color: seed, fontWeight: FontWeight.w800, fontSize: 12, letterSpacing: 1.1)),
                  Text('$doneCount / ${mine.length} done', style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                ]),
              ),
              Text('${(pct * 100).round()}%', style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800, color: shade(seed, -0.08))),
            ]),
            const SizedBox(height: 12),
            GameProgressBar(value: pct, color: seed),
            const SizedBox(height: 8),
            Text(pct == 1 ? 'Perfect day! 🔥' : 'Tap a habit to check in', style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5)),
          ]),
        ),
        if (family.isNotEmpty) const SectionLabel('Family habits · everyone must check in'),
        for (final h in family) _HabitRow(h),
        if (personal.isNotEmpty) const SectionLabel('My habits'),
        for (final h in personal) _HabitRow(h),
        if (mine.isEmpty) const _Empty(),
        const SizedBox(height: 8),
        GameButton(label: 'New habit', icon: Icons.add_rounded, onPressed: () => _addHabit(context)),
        const SectionLabel('This week'),
        for (final (i, e) in scores.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: GameSurface(
              color: cs.surfaceContainerHigh,
              child: Row(children: [
                IconBadge(text: '${i + 1}', tint: i == 0 ? const Color(0xFFFFB300) : seed, filled: i == 0),
                const SizedBox(width: 12),
                Expanded(child: Text(e.key.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15))),
                Text('${e.value} ✓', style: const TextStyle(fontWeight: FontWeight.w800)),
              ]),
            ),
          ),
        GameButton(
          label: 'Share leaderboard',
          icon: Icons.share_rounded,
          style: GameButtonStyle.neutral,
          onPressed: () => whatsapp('', '🏆 Family Habits – this week\n${[for (final (i, e) in scores.indexed) '${['🥇', '🥈', '🥉'].elementAtOrNull(i) ?? '•'} ${e.key.name}: ${e.value} check-ins'].join('\n')}'),
        ),
      ]),
    );
  }

  void _addHabit(BuildContext context) {
    final name = TextEditingController();
    var style = 0;
    var forFamily = true;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        final cs = Theme.of(ctx).colorScheme;
        return Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('New habit', style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 12),
            TextField(controller: name, autofocus: true, decoration: const InputDecoration(labelText: 'e.g. Drink 8 glasses', border: OutlineInputBorder())),
            const SectionLabel('Icon'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (i, s) in styles.indexed)
                GestureDetector(onTap: () => set(() => style = i), child: IconBadge(icon: s.$1, tint: s.$2, filled: style == i)),
            ]),
            const SectionLabel('For'),
            Row(children: [
              for (final (label, fam) in [('Whole family', true), ('Just me', false)])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: GameSurface(
                    radius: 16,
                    color: forFamily == fam ? seed : cs.surfaceContainerHigh,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    onTap: () => set(() => forFamily = fam),
                    child: Text(label, style: TextStyle(fontWeight: FontWeight.w700, color: forFamily == fam ? onColor(seed) : cs.onSurface)),
                  ),
                ),
            ]),
            const SizedBox(height: 16),
            GameButton(
              label: 'Save',
              color: styles[style].$2,
              onPressed: () {
                if (name.text.trim().isEmpty) return;
                store.addHabit(name.text.trim(), style, forFamily ? null : store.me);
                Navigator.pop(ctx);
              },
            ),
          ]),
        );
      }),
    );
  }

  void _addMember(BuildContext context) {
    final name = TextEditingController(), phone = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Add family member', style: Theme.of(ctx).textTheme.titleLarge),
          const SizedBox(height: 12),
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Name', border: OutlineInputBorder())),
          const SizedBox(height: 10),
          TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'WhatsApp number (for nudges)', hintText: '91XXXXXXXXXX', border: OutlineInputBorder())),
          const SizedBox(height: 16),
          GameButton(
            label: 'Save',
            onPressed: () {
              if (name.text.trim().isEmpty) return;
              store.addMember(name.text.trim(), phone.text.trim());
              Navigator.pop(ctx);
            },
          ),
        ]),
      ),
    );
  }
}

class _HabitRow extends StatelessWidget {
  final Habit h;
  const _HabitRow(this.h);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final (icon, color) = styles[h.style % styles.length];
    final done = store.done(h, store.me);
    final pending = h.family ? store.members.where((m) => m.id != store.me && !store.done(h, m.id)).toList() : <Member>[];
    final streak = store.streak(h);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GameSurface(
        color: done ? Color.alphaBlend(color.withValues(alpha: 0.12), cs.surfaceContainerHigh) : cs.surfaceContainerHigh,
        onTap: () => store.toggle(h, store.me),
        child: Row(children: [
          IconBadge(icon: done ? Icons.check_rounded : icon, tint: color, filled: done),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(h.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              Text(
                h.family
                    ? (pending.isEmpty ? '🔥 $streak day family streak' : 'Waiting for ${pending.map((m) => m.name).join(', ')}')
                    : '🔥 $streak day streak',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
              ),
            ]),
          ),
          if (pending.isNotEmpty)
            GameButton(
              label: 'Nudge',
              icon: Icons.notifications_active_rounded,
              expand: false,
              height: 40,
              color: color,
              onPressed: () => whatsapp(pending.first.phone,
                  'Hey ${pending.first.name}! 👀 You haven\'t done "${h.name}" today. Don\'t break our 🔥 $streak day streak!'),
            )
          else
            IconButton(
              icon: const Icon(Icons.more_vert_rounded),
              onPressed: () => _confirmDelete(context),
            ),
        ]),
      ),
    );
  }

  void _confirmDelete(BuildContext context) => showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Delete "${h.name}"?'),
          actions: [
            Row(children: [
              Expanded(child: GameButton(label: 'Cancel', style: GameButtonStyle.neutral, onPressed: () => Navigator.pop(ctx))),
              const SizedBox(width: 10),
              Expanded(
                child: GameButton(
                  label: 'Delete',
                  color: Theme.of(ctx).colorScheme.error,
                  onPressed: () {
                    store.deleteHabit(h);
                    Navigator.pop(ctx);
                  },
                ),
              ),
            ]),
          ],
        ),
      );
}

class _Empty extends StatelessWidget {
  const _Empty();
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Column(children: [
          const IconBadge(icon: Icons.spa_rounded, tint: seed, size: 72),
          const SizedBox(height: 12),
          Text('No habits yet', style: Theme.of(context).textTheme.titleMedium),
        ]),
      );
}
