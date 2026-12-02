import 'package:flutter/material.dart';

import '../emulation/emulator_core.dart';
import '../models/game.dart';
import '../state/app_scope.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/content_width.dart';
import '../widgets/animated_game_case.dart';
import 'emulation_screen.dart';

class GameDetailsScreen extends StatelessWidget {
  const GameDetailsScreen({super.key, required this.gameId});
  final String gameId;

  @override
  Widget build(BuildContext context) {
    final state = context.appState;
    final s = state.strings;
    final game = state.gameById(gameId);
    if (game == null) return Scaffold(appBar: AppBar());

    return Scaffold(
      appBar: AppBar(
        title: Text(game.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        elevation: 0,
        scrolledUnderElevation: 0,
        toolbarHeight: 40,
        titleTextStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
      body: LayoutBuilder(builder: (context, constraints) {
        final wide = constraints.maxWidth >= 720;
        if (wide) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(10, 4, 10, 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: (constraints.maxWidth * .32).clamp(250.0, 340.0),
                  child: Center(
                    child: _AnimationShowcase(
                      child: AspectRatio(
                        aspectRatio: 1.45,
                        child: AnimatedGameCase(title: game.title),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(child: _GameInfo(game: game, compact: true)),
              ],
            ),
          );
        }
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(10, 4, 10, 6),
          child: ContentWidth(
            maxWidth: 680,
            child: Column(
              children: [
                SizedBox(
                  width: double.infinity,
                  child: _AnimationShowcase(
                    child: AspectRatio(
                      aspectRatio: 1.45,
                      child: AnimatedGameCase(title: game.title),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                _GameInfo(game: game),
              ],
            ),
          ),
        );
      }),
    );
  }
}

class _AnimationShowcase extends StatelessWidget {
  const _AnimationShowcase({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF211936), Color(0xFF100E18)],
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFF7655C8).withOpacity(.55)),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF7655C8).withOpacity(.16),
              blurRadius: 20,
              spreadRadius: 1,
            ),
          ],
        ),
        child: child,
      );
}

class _GameInfo extends StatelessWidget {
  const _GameInfo({required this.game, this.compact = false});
  final Game game;
  final bool compact;

  Future<void> _confirmRemove(BuildContext context) async {
    final state = AppScope.read(context);
    final s = state.strings;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(s.removeGame),
        content: Text(s.removeGameConfirmBody),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: Text(s.cancel)),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(s.confirm),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    Navigator.of(context).pop();
    await state.removeGame(game.id);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.appState;
    final s = state.strings;
    final details = Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(children: [
        _InfoRow(label: s.detailsFormat, value: game.format),
        _InfoRow(label: s.detailsSize, value: formatBytes(game.sizeBytes)),
        _InfoRow(label: s.detailsAdded, value: formatDate(game.addedAt, state.language)),
        FutureBuilder<DateTime?>(
          future: defaultEmulatorCore.getLastExit(game.filePath),
          builder: (context, snapshot) {
            final exit = snapshot.data;
            final value = snapshot.connectionState != ConnectionState.done
                ? 'Carregando…'
                : exit == null ? 'Ainda não jogado' : formatDate(exit, state.language);
            return _InfoRow(label: 'Última saída', value: value);
          },
        ),
      ]),
    );
    final warning = state.isMissing(game.id)
        ? Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(children: [
              const Icon(Icons.warning_amber_rounded, size: 18, color: AppColors.danger),
              const SizedBox(width: 8),
              Expanded(child: Text(s.fileMissing, style: const TextStyle(color: AppColors.danger))),
            ]),
          )
        : const SizedBox.shrink();
    final actions = Column(children: [
      SizedBox(
        width: double.infinity,
        child: _PlayButton(game: game, missing: state.isMissing(game.id)),
      ),
      const SizedBox(height: 6),
      Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.danger,
            side: const BorderSide(color: AppColors.danger),
          ),
          onPressed: () => _confirmRemove(context),
          icon: const Icon(Icons.delete_outline),
          label: Text(s.removeGame),
        ),
      ),
    ]);

    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: SingleChildScrollView(child: Column(children: [details, warning]))),
          const SizedBox(height: 8),
          actions,
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        details,
        warning,
        const SizedBox(height: 8),
        actions,
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value, this.selectable = false});
  final String label;
  final String value;
  final bool selectable;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(color: AppColors.charcoal);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: 88,
          child: Text(label, style: const TextStyle(color: AppColors.textMuted, fontWeight: FontWeight.w600)),
        ),
        const SizedBox(width: 8),
        Expanded(child: selectable ? SelectableText(value, style: style) : Text(value, style: style)),
      ]),
    );
  }
}

class _PlayButton extends StatefulWidget {
  const _PlayButton({required this.game, required this.missing});
  final Game game;
  final bool missing;
  @override
  State<_PlayButton> createState() => _PlayButtonState();
}

class _PlayButtonState extends State<_PlayButton> {
  late final Future<EmulatorCoreInfo> _info = defaultEmulatorCore.getInfo();

  @override
  Widget build(BuildContext context) {
    final s = context.appState.strings;
    return FutureBuilder<EmulatorCoreInfo>(
      future: _info,
      builder: (context, snap) {
        final ready = snap.data?.available ?? false;
        return Column(children: [
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: ready && !widget.missing
                  ? () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => EmulationScreen(game: widget.game),
                      ))
                  : null,
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text(s.play),
            ),
          ),
          if (!ready && snap.connectionState == ConnectionState.done) ...[
            const SizedBox(height: 8),
            Row(children: [
              const Icon(Icons.info_outline, size: 16, color: AppColors.textMuted),
              const SizedBox(width: 6),
              Expanded(child: Text(s.playUnavailable, style: const TextStyle(color: AppColors.textMuted, fontSize: 12))),
            ]),
          ],
        ]);
      },
    );
  }
}
