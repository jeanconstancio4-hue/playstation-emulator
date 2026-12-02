import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../emulation/emulator_core.dart';
import '../models/game.dart';
import '../state/app_scope.dart';

/// Tela de jogo com controles táteis conectados ao joypad libretro.
class EmulationScreen extends StatefulWidget {
  const EmulationScreen({super.key, required this.game});
  final Game game;
  @override
  State<EmulationScreen> createState() => _EmulationScreenState();
}

class _EmulationScreenState extends State<EmulationScreen> with WidgetsBindingObserver {
  final EmulatorCore _core = defaultEmulatorCore;
  EmulatorSession? _session;
  String? _error;
  int _inputMask = 0;

  // IDs padrão RETRO_DEVICE_ID_JOYPAD da API libretro.
  static const int _b = 0; // Cross
  static const int _y = 1; // Square
  static const int _select = 2;
  static const int _startButton = 3;
  static const int _up = 4;
  static const int _down = 5;
  static const int _left = 6;
  static const int _right = 7;
  static const int _a = 8; // Circle
  static const int _x = 9; // Triangle
  static const int _l1 = 10;
  static const int _r1 = 11;
  static const int _l2 = 12;
  static const int _r2 = 13;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _start();
  }

  Future<void> _start() async {
    try {
      final session = await _core.loadGame(widget.game.filePath);
      await _core.start();
      if (mounted) setState(() => _session = session);
    } on EmulatorCoreException catch (e) {
      if (mounted) setState(() => _error = e.message ?? e.code);
    }
  }

  void _button(int id, bool down) {
    final next = down ? (_inputMask | (1 << id)) : (_inputMask & ~(1 << id));
    if (next == _inputMask) return;
    setState(() => _inputMask = next);
    _core.setInput(next).catchError((Object _) {});
  }

  Future<void> _showSaveSlots() async {
    await _core.pause();
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => SafeArea(
          child: SizedBox(
            height: MediaQuery.of(sheetContext).size.height * .78,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Column(
                children: [
                  const Text('Saves da partida', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView.separated(
                      itemCount: 5,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final slot = index + 1;
                        return FutureBuilder<bool>(
                          future: _core.hasSave(widget.game.filePath, slot),
                          builder: (context, snapshot) {
                            final exists = snapshot.data ?? false;
                            return FutureBuilder<String?>(
                              future: exists
                                  ? _core.getSaveImagePath(widget.game.filePath, slot)
                                  : Future<String?>.value(null),
                              builder: (context, imageSnapshot) {
                                final imagePath = imageSnapshot.data;
                                final hasImage = imagePath != null && File(imagePath).existsSync();
                                return ListTile(
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                                  leading: hasImage
                                      ? ClipRRect(
                                          borderRadius: BorderRadius.circular(6),
                                          child: Image.file(
                                            File(imagePath),
                                            width: 68,
                                            height: 50,
                                            fit: BoxFit.cover,
                                            errorBuilder: (_, __, ___) => CircleAvatar(child: Text('$slot')),
                                          ),
                                        )
                                      : CircleAvatar(child: Text('$slot')),
                                  title: Text('Slot $slot'),
                                  subtitle: Text(snapshot.connectionState != ConnectionState.done
                                      ? 'Verificando…'
                                      : exists ? 'Save disponível' : 'Vazio'),
                                  trailing: Wrap(
                                    spacing: 0,
                                    children: [
                                      IconButton(
                                        tooltip: 'Salvar neste slot',
                                        icon: const Icon(Icons.save_outlined),
                                        onPressed: () async {
                                          try {
                                            await _core.saveState(widget.game.filePath, slot);
                                            if (!mounted) return;
                                            if (sheetContext.mounted) setSheetState(() {});
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(content: Text('Partida salva no slot $slot.')),
                                            );
                                          } catch (e) {
                                            if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(content: Text('Não foi possível salvar: $e')),
                                            );
                                          }
                                        },
                                      ),
                                      IconButton(
                                        tooltip: 'Carregar este slot',
                                        icon: const Icon(Icons.play_circle_outline),
                                        onPressed: exists ? () async {
                                          try {
                                            await _core.loadState(widget.game.filePath, slot);
                                            if (!mounted) return;
                                            Navigator.of(sheetContext).pop();
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(content: Text('Slot $slot carregado.')),
                                            );
                                          } catch (e) {
                                            if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(content: Text('Não foi possível carregar: $e')),
                                            );
                                          }
                                        } : null,
                                      ),
                                      IconButton(
                                        tooltip: 'Apagar este slot',
                                        icon: const Icon(Icons.delete_outline, color: Colors.red),
                                        onPressed: exists ? () async {
                                          final confirm = await showDialog<bool>(
                                            context: context,
                                            builder: (dialogContext) => AlertDialog(
                                              title: Text('Apagar slot $slot?'),
                                              content: const Text('Esta ação não pode ser desfeita.'),
                                              actions: [
                                                TextButton(
                                                  onPressed: () => Navigator.pop(dialogContext, false),
                                                  child: const Text('Cancelar'),
                                                ),
                                                FilledButton(
                                                  onPressed: () => Navigator.pop(dialogContext, true),
                                                  child: const Text('Apagar'),
                                                ),
                                              ],
                                            ),
                                          );
                                          if (confirm == true) {
                                            await _core.deleteSave(widget.game.filePath, slot);
                                            if (mounted && sheetContext.mounted) setSheetState(() {});
                                          }
                                        } : null,
                                      ),
                                    ],
                                  ),
                                );
                              },
                            );
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (mounted) await _core.start();
  }

  Future<void> _showPauseMenu() async {
    _clearInput();
    await _core.pause();
    if (!mounted) return;
    final choice = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Jogo pausado'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop('exit'),
            child: const Text('Sair'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(dialogContext).pop('continue'),
            icon: const Icon(Icons.play_arrow),
            label: const Text('Continuar'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (choice == 'exit') {
      Navigator.of(context).pop();
    } else {
      await _core.start();
    }
  }

  void _clearInput() {
    if (_inputMask == 0) return;
    setState(() => _inputMask = 0);
    _core.setInput(0).catchError((Object _) {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_session == null) return;
    if (state == AppLifecycleState.resumed) {
      _core.start().catchError((Object _) {});
    } else if (state == AppLifecycleState.paused) {
      _clearInput();
      _core.pause().catchError((Object _) {});
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _core.setInput(0).catchError((Object _) {});
    _core.stop().catchError((Object _) {});
    super.dispose();
  }

  Widget _touchButton(String label, int id, {double size = 54, double fontSize = 17}) {
    return _TouchButton(
      label: label,
      size: size,
      fontSize: fontSize,
      onChanged: (down) => _button(id, down),
    );
  }

  Widget _directionPad() {
    const gap = 5.0;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      _touchButton('▲', _up, size: 48, fontSize: 20),
      Row(mainAxisSize: MainAxisSize.min, children: [
        _touchButton('◀', _left, size: 48, fontSize: 20),
        const SizedBox(width: gap),
        _touchButton('▶', _right, size: 48, fontSize: 20),
      ]),
      _touchButton('▼', _down, size: 48, fontSize: 20),
    ]);
  }

  Widget _actionPad() {
    return SizedBox(width: 158, height: 158, child: Stack(children: [
      Positioned(left: 0, top: 49, child: _touchButton('□', _y, size: 58, fontSize: 24)),
      Positioned(right: 0, top: 49, child: _touchButton('○', _a, size: 58, fontSize: 24)),
      Positioned(left: 45, top: 0, child: _touchButton('△', _x, size: 58, fontSize: 24)),
      Positioned(left: 45, bottom: 0, child: _touchButton('✕', _b, size: 58, fontSize: 24)),
    ]));
  }

  Widget _shoulder(String label, int id) => _touchButton(label, id, size: 54, fontSize: 14);

  @override
  Widget build(BuildContext context) {
    final s = context.appState.strings;
    final session = _session;
    return Scaffold(
      backgroundColor: Colors.black,
      body: _error != null
          ? Center(child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('${s.playFailed}\\n\\n$_error', textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70)),
            ))
          : session == null
              ? const Center(child: CircularProgressIndicator())
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final ratio = session.aspectRatio > 0 ? session.aspectRatio : 4 / 3;
                    final width = constraints.maxWidth < constraints.maxHeight * ratio
                        ? constraints.maxWidth
                        : constraints.maxHeight * ratio;
                    final height = width / ratio;
                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        Center(
                          child: SizedBox(
                            width: width,
                            height: height,
                            child: Texture(textureId: session.textureId),
                          ),
                        ),
                        SafeArea(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                            child: Column(children: [
                              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                                Row(children: [_shoulder('L2', _l2), const SizedBox(width: 6), _shoulder('L1', _l1)]),
                                Row(children: [
                                  _shoulder('R1', _r1),
                                  const SizedBox(width: 6),
                                  _shoulder('R2', _r2),
                                  const SizedBox(width: 10),
                                  IconButton(
                                    tooltip: 'Saves da partida',
                                    onPressed: _showSaveSlots,
                                    icon: const Icon(Icons.save_outlined, color: Colors.white, size: 27),
                                  ),
                                  _TouchButton(
                                    label: 'Ⅱ',
                                    size: 47,
                                    fontSize: 19,
                                    onChanged: (down) {
                                      if (down) _showPauseMenu();
                                    },
                                  ),
                                ]),
                              ]),
                              const Spacer(),
                              Row(crossAxisAlignment: CrossAxisAlignment.end, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                                _directionPad(),
                                Column(mainAxisSize: MainAxisSize.min, children: [
                                  Row(mainAxisSize: MainAxisSize.min, children: [
                                    _touchButton('SELECT', _select, size: 54, fontSize: 10),
                                    const SizedBox(width: 10),
                                    _touchButton('START', _startButton, size: 54, fontSize: 10),
                                  ]),
                                  const SizedBox(height: 8),
                                  _actionPad(),
                                ]),
                              ]),
                            ]),
                          ),
                        ),
                      ],
                    );
                  },
                ),
    );
  }
}

class _TouchButton extends StatelessWidget {
  const _TouchButton({
    required this.label,
    required this.size,
    required this.fontSize,
    required this.onChanged,
  });
  final String label;
  final double size;
  final double fontSize;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => onChanged(true),
      onTapUp: (_) => onChanged(false),
      onTapCancel: () => onChanged(false),
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.blueGrey.withValues(alpha: 0.62),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white70, width: 1.2),
        ),
        child: Text(label, textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: fontSize)),
      ),
    );
  }
}
