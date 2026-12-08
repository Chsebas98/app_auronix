import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:auronix_app/app/core/bloc/dialog-cubit/dialog_cubit.dart';
import 'package:auronix_app/app/network/log_sanitizer.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

abstract class CrashReportingSink {
  void report(String message, String stack);
}

class DebugCrashReportingSink implements CrashReportingSink {
  @override
  void report(String message, String stack) {
    // Replace this sink with a Crashlytics or Sentry adapter when configured.
    debugPrint('Error: $message\n$stack');
  }
}

class CrashReportingService {
  CrashReportingService({
    required DialogCubit dialogCubit,
    CrashReportingSink? sink,
    LogSanitizer? sanitizer,
  }) : _dialogCubit = dialogCubit,
       _sink = sink ?? DebugCrashReportingSink(),
       _sanitizer = sanitizer ?? LogSanitizer();

  final DialogCubit _dialogCubit;
  final CrashReportingSink _sink;
  final LogSanitizer _sanitizer;

  void initialize() {
    ErrorWidget.builder = (_) =>
        ErrorWidget.withDetails(message: 'Algo salió mal.');
    FlutterError.onError = (details) {
      _report(details.exceptionAsString(), details.stack);
      _showErrorDialog();
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      _report(error.toString(), stack);
      _showErrorDialog();
      return true;
    };
  }

  void reportCaught(Object error, StackTrace stack) {
    _report(error.toString(), stack);
  }

  void _report(String message, StackTrace? stack) {
    try {
      _sink.report(
        _sanitizer.sanitize(message),
        _sanitizer.sanitize(stack?.toString() ?? ''),
      );
    } catch (_) {
      // Error reporting must not trigger another uncaught error.
    }
  }

  void _showErrorDialog() {
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      if (_dialogCubit.isClosed) return;
      unawaited(
        _dialogCubit.showConfirm(
          title: 'Error',
          message: 'Algo salió mal. ¿Quieres reintentar?',
          okText: 'Reintentar',
          cancelText: 'Cerrar',
        ),
      );
    });
    binding.ensureVisualUpdate();
  }
}
