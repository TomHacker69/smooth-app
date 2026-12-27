import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mockito/mockito.dart';
import 'package:openfoodfacts/openfoodfacts.dart';
import 'package:provider/provider.dart';
import 'package:rive/rive.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smooth_app/cards/product_cards/smooth_product_card_loading.dart';
import 'package:smooth_app/cards/product_cards/smooth_product_card_not_found.dart';
import 'package:smooth_app/data_models/continuous_scan_model.dart';
import 'package:smooth_app/data_models/news_feed/newsfeed_provider.dart';
import 'package:smooth_app/data_models/preferences/user_preferences.dart';
import 'package:smooth_app/data_models/product_preferences.dart';
import 'package:smooth_app/data_models/user_management_provider.dart';
import 'package:smooth_app/pages/scan/carousel/scan_carousel.dart';
import 'package:smooth_app/pages/scan/carousel/scan_carousel_manager.dart';
import 'package:smooth_app/themes/color_provider.dart';
import 'package:smooth_app/themes/contrast_provider.dart';
import 'package:smooth_app/themes/theme_provider.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../../tests_utils/mocks.dart';

class _NoRiveFile implements FileLoader {
  @override
  Future<File> file() => Completer<File>().future;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeContinuousScanModel extends ChangeNotifier
    implements ContinuousScanModel {
  final List<String> _barcodes = <String>[];
  final Map<String, ScannedProductState> _states =
      <String, ScannedProductState>{};
  String? _latestConsultedBarcode;

  void simulateScan(
    String barcode, {
    ScannedProductState state = ScannedProductState.LOADING,
  }) {
    if (!_barcodes.contains(barcode)) {
      _barcodes.add(barcode);
      _states[barcode] = state;
    }
    _latestConsultedBarcode = barcode;
    notifyListeners();
  }

  void simulateStateChange(String barcode, ScannedProductState state) {
    _states[barcode] = state;
    notifyListeners();
  }

  @override
  List<String> getBarcodes() => _barcodes;

  @override
  ScannedProductState? getBarcodeState(String barcode) => _states[barcode];

  @override
  String? get latestConsultedBarcode => _latestConsultedBarcode;

  @override
  set lastConsultedBarcode(String? barcode) {
    _latestConsultedBarcode = barcode;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAppNewsProvider extends Mock implements AppNewsProvider {
  @override
  AppNewsState get state => const AppNewsStateLoading();

  @override
  bool get hasContent => false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  VisibilityDetectorController.instance.updateInterval = Duration.zero;

  testWidgets(
    'ScanPageCarousel scrolls to newly scanned products and pre-existing selection',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(mockSharedPreferences());
      final UserPreferences userPreferences =
          await UserPreferences.getUserPreferences();
      final ProductPreferences productPreferences = ProductPreferences(
        ProductPreferencesSelection(
          setImportance: userPreferences.setImportance,
          getImportance: userPreferences.getImportance,
          notify: () {},
        ),
      );
      final _FakeContinuousScanModel model = _FakeContinuousScanModel();
      final List<(int, String?)> pageChanges = <(int, String?)>[];

      await tester.pumpWidget(
        Provider<FileLoader>.value(
          value: _NoRiveFile(),
          child: ChangeNotifierProvider<AppNewsProvider>.value(
            value: _FakeAppNewsProvider(),
            child: ChangeNotifierProvider<ContinuousScanModel>.value(
              value: model,
              child: ExternalScanCarouselManager(
                child: MockSmoothApp(
                  userPreferences,
                  UserManagementProvider(),
                  productPreferences,
                  ThemeProvider(userPreferences),
                  TextContrastProvider(userPreferences),
                  ColorProvider(userPreferences),
                  Scaffold(
                    body: SizedBox(
                      height: 450.0,
                      child: ScanPageCarousel(
                        onPageChangedTo: (int page, String? barcode) {
                          pageChanges.add((page, barcode));
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // First scan: page 0 -> page 1 even though CarouselSlider initially had 1 item.
      model.simulateScan('1111111111111');
      await tester.pump();
      // Mid-animation state transition must not abort scrolling to page 1.
      await tester.pump(const Duration(milliseconds: 50));
      model.simulateStateChange(
        '1111111111111',
        ScannedProductState.NOT_FOUND,
      );
      await tester.pump(const Duration(milliseconds: 400));

      expect(pageChanges.last, (1, '1111111111111'));
      final Finder firstCard = find.byWidgetPredicate(
        (Widget widget) =>
            widget is ScanProductCardNotFound &&
            widget.barcode == '1111111111111',
      );
      expect(firstCard, findsOneWidget);
      final double firstCenterX = tester.getCenter(firstCard).dx;
      expect(firstCenterX, greaterThan(0.0));
      expect(firstCenterX, lessThan(800.0));

      // Second scan: page 1 -> page 2.
      model.simulateScan('2222222222222');
      await tester.pump();
      // First tick starts the Ticker at elapsed=0; second advances past 300ms
      // (avoid pumpAndSettle because ScanProductCardLoading animates infinitely).
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 400));

      expect(pageChanges.last, (2, '2222222222222'));
      final Finder secondCard = find.byWidgetPredicate(
        (Widget widget) =>
            widget is ScanProductCardLoading &&
            widget.barcode == '2222222222222',
      );
      expect(secondCard, findsOneWidget);
      final double centerX = tester.getCenter(secondCard).dx;
      expect(centerX, greaterThan(0.0));
      expect(centerX, lessThan(800.0));

      // Scan an already-scanned barcode ('1111111111111'): should scroll back to page 1.
      model.simulateScan('1111111111111');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 400));
      expect(pageChanges.last, (1, '1111111111111'));
      final double firstBackCenterX = tester.getCenter(firstCard).dx;
      expect(firstBackCenterX, greaterThan(0.0));
      expect(firstBackCenterX, lessThan(800.0));
    },
  );

  testWidgets(
    'ScanPageCarousel scrolls to pre-existing latestConsultedBarcode on initial mount',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(mockSharedPreferences());
      final UserPreferences userPreferences =
          await UserPreferences.getUserPreferences();
      final ProductPreferences productPreferences = ProductPreferences(
        ProductPreferencesSelection(
          setImportance: userPreferences.setImportance,
          getImportance: userPreferences.getImportance,
          notify: () {},
        ),
      );
      final _FakeContinuousScanModel model = _FakeContinuousScanModel()
        .._barcodes.addAll(<String>['1111111111111', '2222222222222'])
        .._states['1111111111111'] = ScannedProductState.NOT_FOUND
        .._states['2222222222222'] = ScannedProductState.NOT_FOUND
        .._latestConsultedBarcode = '2222222222222';
      final List<(int, String?)> pageChanges = <(int, String?)>[];

      await tester.pumpWidget(
        Provider<FileLoader>.value(
          value: _NoRiveFile(),
          child: ChangeNotifierProvider<AppNewsProvider>.value(
            value: _FakeAppNewsProvider(),
            child: ChangeNotifierProvider<ContinuousScanModel>.value(
              value: model,
              child: ExternalScanCarouselManager(
                child: MockSmoothApp(
                  userPreferences,
                  UserManagementProvider(),
                  productPreferences,
                  ThemeProvider(userPreferences),
                  TextContrastProvider(userPreferences),
                  ColorProvider(userPreferences),
                  Scaffold(
                    body: SizedBox(
                      height: 450.0,
                      child: ScanPageCarousel(
                        onPageChangedTo: (int page, String? barcode) {
                          pageChanges.add((page, barcode));
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 400));

      expect(pageChanges.last, (2, '2222222222222'));
      final Finder secondCard = find.byWidgetPredicate(
        (Widget widget) =>
            widget is ScanProductCardNotFound &&
            widget.barcode == '2222222222222',
      );
      expect(secondCard, findsOneWidget);
      final double centerX = tester.getCenter(secondCard).dx;
      expect(centerX, greaterThan(0.0));
      expect(centerX, lessThan(800.0));
    },
  );
}
