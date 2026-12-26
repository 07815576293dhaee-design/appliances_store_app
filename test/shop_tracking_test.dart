import 'package:appliances_store_app/widgets/shop_tracking.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

void main() {
  final marks = {
    'offer:a': true,
    'directReservation': {
      'path': 'trip',
      'lines': {
        '0': {'lineKey': 'offer:a'}
      }
    }
  };
  final data = <String, dynamic>{
    'status': 'prepared',
    'preparedAt': Timestamp.fromDate(DateTime(2026, 12, 22, 10, 30)),
    'items': [
      {
        'offerId': 'a',
        'name': 'هونر',
        'quantity': 3,
        'price': 300000,
        'commission': {'unitFee': 15000}
      }
    ]
  };
  final tracked = {
    ...data,
    'adminPreparedLines': marks,
    'shopTracking': {
      'path': 'trip',
      'lines': {
        '0': {'delivered': 1, 'refused': 1, 'courier': 1}
      }
    }
  };
  test('shop then warehouse, no sale until delivery', () {
    expect(trackingLines(data).single.stage, Stage.shop);
    expect(
        trackingLines({
          ...data,
          'adminPreparedLines': {'offer:a': true}
        }).single.stage,
        Stage.warehouse);
    expect(
        trackingLines({
          ...tracked,
          'shopTracking': {'path': 'old'}
        }).single.stage,
        Stage.syncing);
  });
  test('partial sale, refused and courier do not earn money', () {
    final rows = trackingLines(tracked);
    expect(rows.map((e) => e.net), [0, 285000, 0]);
    expect(rows.map((e) => e.stage),
        [Stage.courier, Stage.delivered, Stage.refused]);
    expect(
        trackingLines({
          ...tracked,
          'merchantOutOfStockLines': {'offer:a': true}
        }),
        isEmpty);
    expect(
        trackingLines({
          ...tracked,
          'adminPreparedLines': {
            ...marks,
            'decision:offer:a': {'removed': true}
          }
        }),
        isEmpty);
  });
  final finished = {
    ...tracked,
    'orderId': 'o',
    'fulfillmentBatchId': 'batch',
    'adminPreparedLines': {
      ...marks,
      'directReservation': {
        'path': 'trip',
        'lines': {
          '0': {
            'lineKey': 'offer:a',
            'keys': ['u0', 'u1', 'u2']
          }
        }
      }
    },
    'shopTracking': {
      'path': 'trip',
      'lines': {
        '0': {'delivered': 1, 'refused': 2}
      }
    }
  };
  Map unit(int i) => {
        'received': 123,
        'tracking': {
          'order': 'o',
          'line': 'offer:a',
          'path': 'trip',
          'unit': 'u$i'
        }
      };
  final payment = {
    'received': 123,
    'lines': [unit(0)]
  };
  test('wait for whole batch, acknowledge only the right units in either order',
      () {
    expect(
        trackingGroups([
          finished,
          {...finished, 'status': 'pending'}
        ], {}),
        isEmpty);
    final cash = closedUnits({
      'done': [payment]
    });
    expect(trackingLines(finished, cash).single.count, 2);
    expect(trackingLines(finished, cash).single.stage, Stage.refused);
    final one = closedUnits({
      'history': [unit(1), unit(1)]
    });
    expect(trackingLines(finished, one).last.count, 1);
    final both = closedUnits({
      'history': [unit(1), unit(2)]
    });
    expect(trackingLines(finished, both).single.net, 285000);
    expect(trackingGroups([finished], {...cash, ...both}), isEmpty);
    expect(
        trackingLines({...finished, 'orderId': 'other'}, {...cash, ...both})
            .length,
        2);
  });
  testWidgets('two swipable states, net and returns update independently',
      (t) async {
    Widget show(ClosedUnits c) => MaterialApp(
            home: Scaffold(
                body: ListView(children: [
          ShopTrackingCard(
              code: '123',
              orders: [finished],
              closed: c,
              image: (_) => const SizedBox())
        ])));
    await t.pumpWidget(show({}));
    expect(find.text('285,000 د.ع'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('تم التسليم للزبون'), findsOneWidget);
    await t.pumpWidget(show(closedUnits({
      'done': [payment]
    })));
    expect(find.text('0 د.ع'), findsOneWidget);
    expect(find.text('مسترجعة'), findsOneWidget);
    await t.pumpWidget(show(closedUnits({
      'done': [payment],
      'history': [unit(1), unit(2)]
    })));
    expect(find.text('مسترجعة'), findsNothing);
  });
  testWidgets('compact summary, date and live change', (tester) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Widget card(Map d) => MaterialApp(
            home: Scaffold(
                body: ListView(children: [
          ShopTrackingCard(
              code: '57827246',
              orders: [d],
              image: (_) => const SizedBox(width: 55, height: 68))
        ])));
    await tester.pumpWidget(card(data));
    expect(find.text('تم التجهيز'), findsOneWidget);
    await tester.pumpWidget(card(tracked));
    expect(find.text('بعهدة المندوب'), findsOneWidget);
    expect(find.text('600,000 د.ع'), findsOneWidget);
    expect(find.text('1 / 3'), findsOneWidget);
    expect(find.textContaining('22/12/2026'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
