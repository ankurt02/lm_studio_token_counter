import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' as p;

class BackendProcessManager {
  Process? _backendProcess;

  String get _backendExePath {
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    return p.join(exeDir, 'token_counter_backend.exe');
  }

  Future<bool> _isPort8080Open() async {
    try {
      final socket = await Socket.connect(
        '127.0.0.1',
        8080,
        timeout: const Duration(milliseconds: 300),
      );
      socket.destroy();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> startIfNeeded() async {
    if (kIsWeb || !Platform.isWindows) return;
    if (await _isPort8080Open()) return;

    final backendFile = File(_backendExePath);
    if (!await backendFile.exists()) return;

    _backendProcess = await Process.start(
      backendFile.path,
      [],
      workingDirectory: backendFile.parent.path,
      mode: ProcessStartMode.normal,
    );
  }

  Future<void> stop() async {
    if (kIsWeb) return;
    if (_backendProcess != null) {
      _backendProcess!.kill(ProcessSignal.sigterm);
      _backendProcess = null;
    }
    if (Platform.isWindows) {
      await Process.run('taskkill', ['/F', '/IM', 'token_counter_backend.exe']);
    }
  }
}