import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tomatension/services/sync_service.dart';
import 'package:tomatension/widgets/sync_status_card.dart';

void main() {
  testWidgets('muestra el estado de los envíos', (tester) async {
    final service = SyncService(client: MockClient((_) async => http.Response('', 200)));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SyncStatusCard(syncService: service))));
    expect(find.byType(Icon), findsNothing);

    service.status.value = const SyncStatus();
    await tester.pump();
    expect(find.text('Todo enviado al servidor'), findsOneWidget);
    expect(find.byTooltip('Reintentar ahora'), findsNothing);

    service.status.value = const SyncStatus(pending: 2);
    await tester.pump();
    expect(find.textContaining('2 cambios por enviar'), findsOneWidget);
    expect(find.byTooltip('Reintentar ahora'), findsOneWidget);

    service.status.value = const SyncStatus(pending: 2, rejected: 1);
    await tester.pump();
    expect(find.textContaining('no aceptó 1 cambio'), findsOneWidget);
  });
}
