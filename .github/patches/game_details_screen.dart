import 'package:flutter/material.dart';

import '../emulation/emulator_core.dart';
import '../models/game.dart';
import '../state/app_scope.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/brand_title.dart';
import '../widgets/content_width.dart';
import '../widgets/game_cover.dart';
import 'emulation_screen.dart';

class GameDetailsScreen extends StatelessWidget {
  const GameDetailsScreen({super.key, required this.gameId});
  final String gameId;

  @override
  Widget build(BuildContext context) {
    final state = context.appState;
    final s = state.strings;
    final game = state.gameById(gameId);
    if (game == null) return Scaffold(appBar: AppBar(bottom: const AccentStripe()));

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 48,
        title: Text(game.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18)),
        bottom: const AccentStripe(),
        actions: [
          IconButton(
            tooltip: game.isFavorite ? s.removeFavorite : s.addFavorite,
            icon: Icon(game.isFavorite ? Icons.star_rounded : Icons.star_outline_rounded),
            onPressed: () => state.toggleFavorite(game.id),
          ),
        ],
      ),
      body: LayoutBuilder(builder: (context, constraints) {
        final wide = constraints.maxWidth >= 720;
        if (wide) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(22, 14, 22, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: (constraints.maxWidth * .28).clamp(220.0, 330.0),
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: .85,
                      child: GameCover(format: game.format, title: game.title),
                    ),
                  ),
                ),
                const SizedBox(width: 24),
                Expanded(child: _GameInfo(game: game, compact: true)),
              ],
            ),
          );
        }
        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ContentWidth(
            maxWidth: 680,
            child: Column(
              children: [
                SizedBox(
                  width: 220,
                  child: AspectRatio(
                    aspectRatio: .85,
                    child: GameCover(format: game.format, title: game.title),
                  ),
                ),
                const SizedBox(height: 20),
                _GameInfo(game: game),
              ],
            ),
          ),
        );
      }),
    );
  }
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
    final last = game.lastOpenedAt;
    final details = Container(
      padding: const EdgeInsets.all(14),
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
                : exit == null ? 'Ainda não jogado' : '${formatDate(exit, state.language)} às ${exit.hour.toString().padLeft(2, '0')}:${exit.minute.toString().padLeft(2, '0')}';
            return _InfoRow(label: 'Última saída', value: value);
          },
        ),
        _InfoRow(label: s.detailsFile, value: game.filePath, selectable: true),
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
          Text(game.title, maxLines: 2, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800, color: AppColors.charcoal)),
          const SizedBox(height: 10),
          Expanded(child: SingleChildScrollView(child: Column(children: [details, warning]))),
          const SizedBox(height: 8),
          actions,
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(game.title, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: AppColors.charcoal)),
        const SizedBox(height: 16),
        details,
        warning,
        const SizedBox(height: 16),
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
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: 120,
          child: Text(label, style: const TextStyle(color: AppColors.textMuted, fontWeight: FontWeight.w600)),
        ),
        const SizedBox(width: 12),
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
