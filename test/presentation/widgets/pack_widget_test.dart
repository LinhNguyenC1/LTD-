import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:an_lanh/data/models/cached_product.dart';
import 'package:an_lanh/data/models/cached_product_adapter.dart';
import 'package:an_lanh/data/models/food.dart';
import 'package:an_lanh/data/models/scan_history_item.dart';
import 'package:an_lanh/presentation/widgets/pack_widget.dart';

const List<int> _valid1x1Png = [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
];

Food _makeFood({String? imageUrl}) {
  return Food(
    id: 'test-id',
    brand: 'An Mộc',
    name: 'Bánh yến mạch',
    weight: '100 g',
    barcode: '8934567890456',
    tone: 'green',
    result: Result.good,
    sugar: '4 g',
    salt: '0.1 g',
    nova: '3',
    nutriScore: 'B',
    ecoScore: 'A',
    reason: 'Đủ dữ liệu',
    ingredients: 'Yến mạch',
    allergenWarning: 'Không có',
    scanDate: 'Hôm nay',
    summaryTags: 'Tốt',
    imageUrl: imageUrl,
  );
}

void main() {
  group('PackWidget - 3-Tier Image Rendering', () {
    testWidgets('Tier 3: renders fallback illustrated pack when imageUrl is null',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: PackWidget(food: _makeFood(imageUrl: null))),
        ),
      );

      expect(find.byType(Image), findsNothing);
      expect(find.text('An Mộc'), findsOneWidget);
      expect(find.text('yến mạch'), findsOneWidget);
      expect(find.text('100 g'), findsOneWidget);
    });

    testWidgets('Tier 1: builds Image.network for https URL and falls back on error',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PackWidget(
              food: _makeFood(
                imageUrl: 'https://images.openfoodfacts.org/test.jpg',
              ),
            ),
          ),
        ),
      );

      final imageFinder = find.byType(Image);
      expect(imageFinder, findsOneWidget);
      final imageWidget = tester.widget<Image>(imageFinder);
      expect(imageWidget.image, isA<NetworkImage>());

      // In Flutter tests, HTTP returns 400 -> errorBuilder falls back cleanly
      await tester.pumpAndSettle();
      expect(find.text('An Mộc'), findsOneWidget);
      expect(find.text('100 g'), findsOneWidget);
    });

    testWidgets('Tier 2: renders Image.file when local file exists',
        (tester) async {
      final tempDir = Directory.systemTemp.createTempSync('pack_widget_test_');
      addTearDown(() {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });

      final imgFile = File('${tempDir.path}/sample.png')
        ..writeAsBytesSync(_valid1x1Png);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PackWidget(food: _makeFood(imageUrl: imgFile.path), small: true),
          ),
        ),
      );
      await tester.pump();

      final imageFinder = find.byType(Image);
      expect(imageFinder, findsOneWidget);
      final imageWidget = tester.widget<Image>(imageFinder);
      expect(imageWidget.image, isA<FileImage>());
      expect(tester.takeException(), isNull);
    });

    testWidgets('Tier 2 fallback: renders fallback pack when local file does not exist',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PackWidget(
              food: _makeFood(imageUrl: '/non_existent/path/image.png'),
            ),
          ),
        ),
      );

      expect(find.byType(Image), findsNothing);
      expect(find.text('An Mộc'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Adapters - imageUrl Propagation', () {
    test('CachedProduct.toFood and ScanHistoryItem.toFood preserve imageUrl', () {
      const url = 'https://images.openfoodfacts.org/product.jpg';
      final cached = CachedProduct(
        id: 1,
        barcode: '3017620422003',
        productName: 'Nutella',
        imageUrl: url,
        cachedAt: '2026-12-15',
      );
      expect(cached.toFood().imageUrl, url);

      final historyItem = ScanHistoryItem(
        id: 1,
        productId: 1,
        evaluationStatus: 'SAFE',
        scannedAt: '2026-12-15T10:00:00',
        productName: 'Nutella',
        imageUrl: url,
      );
      expect(historyItem.toFood().imageUrl, url);
    });
  });
}
