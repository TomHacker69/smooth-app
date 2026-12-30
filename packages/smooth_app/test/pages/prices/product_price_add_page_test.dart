import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:openfoodfacts/openfoodfacts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smooth_app/data_models/preferences/user_preferences.dart';
import 'package:smooth_app/data_models/product_preferences.dart';
import 'package:smooth_app/data_models/user_management_provider.dart';
import 'package:smooth_app/pages/prices/price_amount_field.dart';
import 'package:smooth_app/pages/prices/price_amount_model.dart';
import 'package:smooth_app/pages/prices/price_meta_product.dart';
import 'package:smooth_app/pages/prices/price_model.dart';
import 'package:smooth_app/pages/prices/product_price_add_page.dart';
import 'package:smooth_app/themes/color_provider.dart';
import 'package:smooth_app/themes/contrast_provider.dart';
import 'package:smooth_app/themes/theme_provider.dart';
import 'package:smooth_app/widgets/smooth_expandable_floating_action_button.dart';

import '../../tests_utils/local_database_mock.dart';
import '../../tests_utils/mocks.dart';

class _PendingPriceModel extends PriceModel {
  _PendingPriceModel()
    : super(
        proofType: ProofType.receipt,
        currency: Currency.EUR,
        multipleProducts: false,
      );

  final Completer<void> saved = Completer<void>();
  bool saveStarted = false;

  @override
  bool get hasChanged => true;

  @override
  String? checkParameters(BuildContext context) => null;

  @override
  Future<void> addTask(
    BuildContext context, {
    required bool displaySnackbar,
  }) {
    saveStarted = true;
    return saved.future;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    SharedPreferences.setMockInitialValues(mockSharedPreferences());
  });

  for (final bool disposeBeforeSave in <bool>[false, true]) {
    testWidgets(
      disposeBeforeSave
          ? 'completing a save after disposal does not access the old context'
          : 'completing a save while mounted closes the price page',
      (WidgetTester tester) async {
        final UserPreferences preferences =
            await UserPreferences.getUserPreferences();
        await preferences.setFlag(
          UserPreferences.TAG_PRICE_PRIVACY_WARNING,
          true,
        );
        final ProductPreferences productPreferences = ProductPreferences(
          ProductPreferencesSelection(
            setImportance: preferences.setImportance,
            getImportance: preferences.getImportance,
            notify: () {},
          ),
        );
        final _PendingPriceModel model = _PendingPriceModel();
        addTearDown(model.dispose);

        await tester.pumpWidget(
          MockSmoothApp(
            preferences,
            UserManagementProvider(),
            productPreferences,
            ThemeProvider(preferences),
            TextContrastProvider(preferences),
            ColorProvider(preferences),
            const Scaffold(body: Text('Home')),
          ),
        );
        final NavigatorState navigator = tester.state<NavigatorState>(
          find.byType(Navigator),
        );
        final MaterialPageRoute<void> route = MaterialPageRoute<void>(
          builder: (BuildContext context) => ProductPriceAddPage(model),
        );
        unawaited(navigator.push(route));
        await tester.pumpAndSettle();

        await tester.tap(find.byType(SmoothExpandableFloatingActionButton));
        await tester.pump();
        expect(model.saveStarted, isTrue);

        if (disposeBeforeSave) {
          navigator.removeRoute(route);
          await tester.pumpAndSettle();
          expect(find.byType(ProductPriceAddPage), findsNothing);
        }

        model.saved.complete();
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(ProductPriceAddPage), findsNothing);
        expect(find.text('Home'), findsOneWidget);
      },
    );
  }

  testWidgets(
    'PriceAmountField keeps focus and entered value when PriceModel updates',
    (WidgetTester tester) async {
      final UserPreferences preferences =
          await UserPreferences.getUserPreferences();
      final ProductPreferences productPreferences = ProductPreferences(
        ProductPreferencesSelection(
          setImportance: preferences.setImportance,
          getImportance: preferences.getImportance,
          notify: () {},
        ),
      );
      final PriceModel model = PriceModel(
        proofType: ProofType.receipt,
        currency: Currency.EUR,
        multipleProducts: false,
        initialProduct: PriceMetaProduct.product(
          Product(barcode: '3017620422003', productName: 'Test product'),
        ),
      );
      addTearDown(model.dispose);

      await tester.pumpWidget(
        MockSmoothApp(
          preferences,
          UserManagementProvider(),
          productPreferences,
          ThemeProvider(preferences),
          TextContrastProvider(preferences),
          ColorProvider(preferences),
          ProductPriceAddPage(model),
          localDatabase: MockLocalDatabase(),
        ),
      );
      await tester.pumpAndSettle();

      final Finder textFieldFinder = find.descendant(
        of: find.byType(PriceAmountField),
        matching: find.byType(EditableText),
      );
      await tester.scrollUntilVisible(
        textFieldFinder,
        200.0,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(textFieldFinder);
      await tester.enterText(textFieldFinder, '4.50');
      await tester.pump();

      final EditableTextState beforeUpdate = tester.state<EditableTextState>(
        textFieldFinder,
      );
      expect(beforeUpdate.widget.focusNode.hasFocus, isTrue);

      model.currency = Currency.USD;
      await tester.pump();

      final EditableTextState afterUpdate = tester.state<EditableTextState>(
        textFieldFinder,
      );
      expect(afterUpdate.widget.focusNode.hasFocus, isTrue);
      expect(afterUpdate.textEditingValue.text, '4.50');
    },
  );

  testWidgets(
    'removing the first price item keeps the second item state intact',
    (WidgetTester tester) async {
      final UserPreferences preferences =
          await UserPreferences.getUserPreferences();
      final ProductPreferences productPreferences = ProductPreferences(
        ProductPreferencesSelection(
          setImportance: preferences.setImportance,
          getImportance: preferences.getImportance,
          notify: () {},
        ),
      );
      final PriceModel model =
          PriceModel(
            proofType: ProofType.receipt,
            currency: Currency.EUR,
            multipleProducts: true,
            initialProduct: PriceMetaProduct.product(
              Product(barcode: '1111111111111', productName: 'First'),
            ),
          )..add(
            PriceAmountModel(
              product: PriceMetaProduct.product(
                Product(barcode: '2222222222222', productName: 'Second'),
              ),
            ),
          );
      addTearDown(model.dispose);

      await tester.pumpWidget(
        MockSmoothApp(
          preferences,
          UserManagementProvider(),
          productPreferences,
          ThemeProvider(preferences),
          TextContrastProvider(preferences),
          ColorProvider(preferences),
          ProductPriceAddPage(model),
          localDatabase: MockLocalDatabase(),
        ),
      );
      await tester.pumpAndSettle();

      final Finder fields = find.descendant(
        of: find.byType(PriceAmountField),
        matching: find.byType(EditableText),
      );
      await tester.scrollUntilVisible(
        find.byType(PriceAmountField).first,
        200.0,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(fields, findsNWidgets(2));
      await tester.enterText(fields.at(0), '1.11');
      await tester.scrollUntilVisible(
        fields.at(1),
        200.0,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.enterText(fields.at(1), '2.22');
      await tester.pump();

      model.removeAt(0);
      await tester.pumpAndSettle();

      expect(fields, findsOneWidget);
      final EditableTextState remaining = tester.state<EditableTextState>(
        fields.first,
      );
      expect(remaining.textEditingValue.text, '2.22');
    },
  );
}
