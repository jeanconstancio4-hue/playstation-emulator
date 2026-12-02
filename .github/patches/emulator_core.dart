import 'package:flutter/services.dart';

class EmulatorCoreInfo {
  const EmulatorCoreInfo({required this.available, this.name, this.version, this.abi, this.validExtensions});
  final bool available;
  final String? name;
  final String? version;
  final String? abi;
  final String? validExtensions;
  List<String> get supportedExtensions => (validExtensions ?? '').split('|').where((e) => e.isNotEmpty).map((e) => e.toLowerCase()).toList(growable: false);
  static const unavailable = EmulatorCoreInfo(available: false);
}

class EmulatorSession {
  const EmulatorSession({required this.textureId, required this.width, required this.height, required this.aspectRatio});
  final int textureId;
  final int width;
  final int height;
  final double aspectRatio;
}

class EmulatorCoreException implements Exception {
  const EmulatorCoreException(this.code, [this.message]);
  final String code;
  final String? message;
  @override
  String toString() => 'EmulatorCoreException($code${message == null ? '' : ': $message'})';
}

abstract class EmulatorCore {
  Future<EmulatorCoreInfo> getInfo();
  Future<EmulatorSession> loadGame(String path);
  Future<void> start();
  Future<void> pause();
  Future<void> setInput(int mask);
  Future<void> saveState(String gamePath, int slot);
  Future<void> loadState(String gamePath, int slot);
  Future<DateTime?> getLastExit(String gamePath);
  Future<bool> hasSave(String gamePath, int slot);
  Future<String?> getSaveImagePath(String gamePath, int slot);
  Future<void> deleteSave(String gamePath, int slot);
  Future<void> stop();
}

class UnavailableEmulatorCore implements EmulatorCore {
  const UnavailableEmulatorCore();
  Never _fail() => throw const EmulatorCoreException('CORE_NOT_AVAILABLE');
  @override
  Future<EmulatorCoreInfo> getInfo() async => EmulatorCoreInfo.unavailable;
  @override
  Future<EmulatorSession> loadGame(String path) async => _fail();
  @override
  Future<void> start() async => _fail();
  @override
  Future<void> pause() async => _fail();
  @override
  Future<void> setInput(int mask) async => _fail();
  @override
  Future<void> saveState(String gamePath, int slot) async => _fail();
  @override
  Future<void> loadState(String gamePath, int slot) async => _fail();
  @override
  Future<DateTime?> getLastExit(String gamePath) async => null;
  @override
  Future<bool> hasSave(String gamePath, int slot) async => false;
  @override
  Future<String?> getSaveImagePath(String gamePath, int slot) async => null;
  @override
  Future<void> deleteSave(String gamePath, int slot) async => _fail();
  @override
  Future<void> stop() async => _fail();
}

class MethodChannelEmulatorCore implements EmulatorCore {
  MethodChannelEmulatorCore({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(channelName);
  static const channelName = 'playstation_emulator/core';
  final MethodChannel _channel;

  Future<T?> _call<T>(String method, [Object? args]) async {
    try {
      return await _channel.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      throw EmulatorCoreException(e.code, e.message);
    }
  }

  @override
  Future<EmulatorCoreInfo> getInfo() async {
    try {
      final m = await _call<Map<Object?, Object?>>('getCoreInfo');
      if (m == null) return EmulatorCoreInfo.unavailable;
      return EmulatorCoreInfo(
        available: m['available'] == true,
        name: m['name'] as String?,
        version: m['version'] as String?,
        abi: m['abi'] as String?,
        validExtensions: m['validExtensions'] as String?,
      );
    } on MissingPluginException {
      return EmulatorCoreInfo.unavailable;
    }
  }

  @override
  Future<EmulatorSession> loadGame(String path) async {
    final m = await _call<Map<Object?, Object?>>('loadGame', {'path': path});
    if (m == null) throw const EmulatorCoreException('LOAD_FAILED');
    final w = (m['width'] as num).toInt();
    final h = (m['height'] as num).toInt();
    final ar = (m['aspectRatio'] as num?)?.toDouble() ?? 0;
    return EmulatorSession(
      textureId: (m['textureId'] as num).toInt(),
      width: w,
      height: h,
      aspectRatio: ar > 0 ? ar : (h == 0 ? 4 / 3 : w / h),
    );
  }

  @override
  Future<void> start() => _call<void>('start');
  @override
  Future<void> pause() => _call<void>('pause');
  @override
  Future<void> setInput(int mask) => _call<void>('setInput', {'mask': mask});
  @override
  Future<void> saveState(String gamePath, int slot) => _call<void>('saveState', {'path': gamePath, 'slot': slot});
  @override
  Future<void> loadState(String gamePath, int slot) => _call<void>('loadState', {'path': gamePath, 'slot': slot});
  @override
  Future<DateTime?> getLastExit(String gamePath) async {
    final millis = await _call<int>('getLastExit', {'path': gamePath});
    return millis == null || millis <= 0 ? null : DateTime.fromMillisecondsSinceEpoch(millis);
  }
  @override
  Future<bool> hasSave(String gamePath, int slot) async => (await _call<bool>('hasSave', {'path': gamePath, 'slot': slot})) ?? false;
  @override
  Future<String?> getSaveImagePath(String gamePath, int slot) => _call<String>('getSaveImage', {'path': gamePath, 'slot': slot});
  @override
  Future<void> deleteSave(String gamePath, int slot) => _call<void>('deleteSave', {'path': gamePath, 'slot': slot});
  @override
  Future<void> stop() => _call<void>('stop');
}

EmulatorCore defaultEmulatorCore = MethodChannelEmulatorCore();
