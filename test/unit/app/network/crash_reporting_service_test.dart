import 'dart:ui' show ErrorCallback, PlatformDispatcher;

import 'package:auronix_app/app/core/bloc/dialog-cubit/dialog_cubit.dart';
import 'package:auronix_app/app/core/bloc/domain/interfaces/dialog_presentation.dart';
import 'package:auronix_app/app/network/crash_reporting_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeSink implements CrashReportingSink {
  final reports = <(String, String)>[];

  @override
  void report(String message, String stack) => reports.add((message, stack));
}

class FakeDialogCubit extends DialogCubit {
  final calls = <(String, String, String, String)>[];

  @override
  Future<bool> showConfirm({
    required String title,
    required String message,
    String okText = 'Aceptar',
    String cancelText = 'Cancelar',
    DialogPresentation presentation = DialogPresentation.stack,
  }) async {
    calls.add((title, message, okText, cancelText));
    return false;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FlutterExceptionHandler? previousFlutterHandler;
  late ErrorCallback? previousPlatformHandler;
  late ErrorWidgetBuilder previousErrorWidgetBuilder;
  late FakeSink sink;
  late FakeDialogCubit dialog;
  late CrashReportingService service;
  FlutterExceptionHandler? installedHandler;

  setUp(() {
    previousFlutterHandler = FlutterError.onError;
    previousPlatformHandler = PlatformDispatcher.instance.onError;
    previousErrorWidgetBuilder = ErrorWidget.builder;
    sink = FakeSink();
    dialog = FakeDialogCubit();
    service = CrashReportingService(dialogCubit: dialog, sink: sink);
    service.initialize();
    installedHandler = FlutterError.onError;
  });

  tearDown(() async {
    FlutterError.onError = previousFlutterHandler;
    PlatformDispatcher.instance.onError = previousPlatformHandler;
    ErrorWidget.builder = previousErrorWidgetBuilder;
    await dialog.close();
  });

  testWidgets('T50-C1 T50-C3 T50-C5: captura FlutterError y solicita diálogo', (
    tester,
  ) async {
    // TestWidgetsFlutterBinding reinstalls its own FlutterError.onError
    // between setUp() and the test body for its own exception tracking, so
    // the global field no longer points at CrashReportingService's handler
    // by the time the test body runs. Invoke the captured reference instead.
    installedHandler!(
      FlutterErrorDetails(
        exception: Exception('password: secret'),
        stack: StackTrace.fromString('at persona@example.com'),
      ),
    );
    expect(sink.reports, hasLength(1));
    expect(sink.reports.single.$1, isNot(contains('secret')));
    expect(sink.reports.single.$2, isNot(contains('persona@example.com')));
    final details = FlutterErrorDetails(
      exception: Exception('password: secret'),
    );
    final errorWidget = ErrorWidget.builder(details) as ErrorWidget;
    expect(errorWidget.message, isNot(contains('secret')));
    await tester.pump();
    expect(dialog.calls, [
      ('Error', 'Algo salió mal. ¿Quieres reintentar?', 'Reintentar', 'Cerrar'),
    ]);
  });

  testWidgets('T50-C1 T50-C3 T50-C5: captura error de plataforma', (
    tester,
  ) async {
    final handled = PlatformDispatcher.instance.onError!(
      Exception('token: private-value'),
      StackTrace.fromString('at -12.345, 77.123'),
    );
    expect(handled, isTrue);
    expect(sink.reports.single.$1, isNot(contains('private-value')));
    expect(sink.reports.single.$2, isNot(contains('-12.345, 77.123')));
    await tester.pump();
    expect(dialog.calls, hasLength(1));
  });

  testWidgets('T50-C3: errores capturados se reportan sin diálogo', (
    tester,
  ) async {
    service.reportCaught(
      Exception('person@example.com'),
      StackTrace.fromString('token: secret'),
    );
    expect(sink.reports.single.$1, isNot(contains('person@example.com')));
    expect(sink.reports.single.$2, isNot(contains('secret')));
    await tester.pump();
    expect(dialog.calls, isEmpty);
  });
}
